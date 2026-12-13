#-------------------------------------------------------------------------------
# gxdk_bone_stretch.gd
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

class_name GXDKBoneStretch
extends RefCounted

## GXDK Bone Stretch
##
## Lengthens or narrows a bone's mesh without scaling the bone, so its children inherit nothing.
##
## A [Skeleton3D] bone pose holds a position, a rotation and a scale, but no shear. A bone scaled
## non-uniformly (an arm lengthened without thickening it) passes that scale on to its children,
## and a child turned against it (a bent wrist) comes out sheared: the hand and its fingers skew,
## and [method Skeleton3D.set_bone_global_pose] can't undo it.[br]
## Here the bone keeps an orthonormal pose and the scale goes into its skinning only, as the
## bone's [b]skin scale[/b] ([method Skeleton3D.set_bone_skin_scale], Godot 4.8): the engine
## scales the bone's mesh along the bone's own axes and passes nothing on to its children. So do
## the descendants that hang from the bone outside its chain (twist bones), whose positions are
## scaled too. The mesh looks the same as with a scaled bone; the next bone of the chain (placed
## by whoever calls) and everything under it keep their shape. The skin scale stays on the
## skeleton until it is written again: a bone that is no longer stretched gets (1, 1, 1) back.[br]
## A skin scale only scales along the bone's axes. A bone whose next bone is further than
## [constant AXIS_ALIGNED] from all three of them gets the scale in its [b]bind poses[/b]
## instead, as before Godot 4.8: the first time, the skins of the meshes of the skeleton are
## duplicated (two instances of a model do not share theirs) and [method rest_skin] gives the
## skin with the bind poses as they came.[br]
## There is one per skeleton, created on the first stretch. It owns the skin scale of the bones
## it stretches.


#region Constants
## Cosine of the largest angle (1 degree) between the direction a bone is stretched in and one
## of its own axes for the scale to go into the bone's skin scale; further off, it goes into the
## bind poses.
const AXIS_ALIGNED := 0.99985

const _META := &"_gxdk_bone_stretch"
const _REST_SKIN_META := &"_gxdk_rest_skin"
# Where the scale of a bone's mesh is now.
const _NOWHERE := 0
const _IN_SKIN_SCALE := 1
const _IN_BINDS := 2
#endregion


#region Public variables
## With false, every bone is scaled through the bind poses, as before Godot 4.8: to compare both
## ways, or for a skeleton whose bones' skin scale something else writes.
static var use_skin_scale := true
#endregion


#region Private variables
var _skel: Skeleton3D
var _version := -1                 # Skeleton3D.get_version() the tables below were sized for
var _entries: Array[_Entry] = []   # per bone: its stretch, or null
var _where := PackedByteArray()    # per bone: _NOWHERE, _IN_SKIN_SCALE or _IN_BINDS
# Bind poses (read, and the skins duplicated, when the first bone needs them).
var _skins_read := false
var _skins: Array[Skin] = []
var _rest_binds: Array = []        # per skin: Array of Transform3D as imported
var _bind_bones: Array = []        # per skin: PackedInt32Array, bone of each bind
var _applied := {}                 # bone -> Basis in its bind poses
#endregion


#region Public functions
## Scales the mesh of [param bone] by [param along] in the direction of [param child] (its next
## bone in the chain, which the caller places). Call it after posing the bone for the frame.
static func set_stretch(skel: Skeleton3D, bone: int, child: int, along: float) -> void:
	var s := _of(skel, not is_equal_approx(along, 1.0))
	if s:
		s._update(bone, child, along, -1.0)


## Scales the mesh of [param bone] by [param across] around the direction of [param child],
## keeping its length.
static func set_thickness(skel: Skeleton3D, bone: int, child: int, across: float) -> void:
	var s := _of(skel, not is_equal_approx(across, 1.0))
	if s:
		s._update(bone, child, -1.0, across)


## Leaves the mesh of [param bone] as it came.
static func reset(skel: Skeleton3D, bone: int) -> void:
	var s := _of(skel, false)
	var e := s._entry(bone) if s else null
	if e:
		s._update(bone, e.child, 1.0, 1.0)


## Scale of [param bone]'s mesh: Vector2(along, across); (1, 1) if it is not stretched.
static func get_stretch(skel: Skeleton3D, bone: int) -> Vector2:
	var s := _of(skel, false)
	var e := s._entry(bone) if s else null
	return Vector2(e.along, e.across) if e else Vector2.ONE


## The skin [param skin] was duplicated from, with the bind poses as they came (to measure the
## mesh at rest); [param skin] itself if it was not (a stretch that goes into the bones' skin
## scale does not touch the skins).
static func rest_skin(skin: Skin) -> Skin:
	if skin and skin.has_meta(_REST_SKIN_META):
		return skin.get_meta(_REST_SKIN_META) as Skin
	return skin
#endregion


#region Private functions
static func _of(skel: Skeleton3D, create: bool) -> GXDKBoneStretch:
	if skel.has_meta(_META):
		return skel.get_meta(_META) as GXDKBoneStretch
	if not create or Engine.is_editor_hint():
		return null
	var s := GXDKBoneStretch.new()
	s._skel = skel
	skel.set_meta(_META, s)
	return s


func _entry(bone: int) -> _Entry:
	return _entries[bone] if bone >= 0 and bone < _entries.size() else null


# Duplicates the skins of the meshes deformed by the skeleton and reads their binds.
func _read_skins() -> void:
	_skins_read = true
	var skel := _skel
	var root: Node = skel.owner if skel.owner else skel.get_parent()
	if not root:
		root = skel
	var copies := {}
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.get_node_or_null(mi.skeleton) != skel:
			continue
		var original := mi.skin
		var key: Variant = original if original else mi
		if not copies.has(key):
			var rest := original if original else skel.create_skin_from_rest_transforms()
			var copy := rest.duplicate() as Skin
			copy.set_meta(_REST_SKIN_META, rest)
			copies[key] = copy
			_skins.append(copy)
			var binds: Array[Transform3D] = []
			var bones := PackedInt32Array()
			for i in copy.get_bind_count():
				binds.append(copy.get_bind_pose(i))
				var b := copy.get_bind_bone(i)
				var bind_name := copy.get_bind_name(i)
				if bind_name != &"":
					b = skel.find_bone(bind_name)
				bones.append(b)
			_rest_binds.append(binds)
			_bind_bones.append(bones)
		mi.skin = copies[key]


func _update(bone: int, child: int, along: float, across: float) -> void:
	if _skel.get_version() != _version:
		# Bones added or renamed: the tables grow and the followers are looked for again.
		_version = _skel.get_version()
		_entries.resize(_skel.get_bone_count())
		_where.resize(_skel.get_bone_count())
	if bone < 0 or bone >= _entries.size():
		return
	var e := _entries[bone]
	if e == null:
		e = _Entry.new()
		_entries[bone] = e
	if e.child != child or e.version != _version:
		e.child = child
		e.version = _version
		e.offset = Vector3.INF
		e.find_followers(_skel, bone)
	if along > 0.0:
		e.along = along
	if across > 0.0:
		e.across = across
	# Not stretched, and already written so: nothing to do (the usual frame of an arm within
	# reach).
	var plain := is_equal_approx(e.along, 1.0) and is_equal_approx(e.across, 1.0)
	if plain and e.plain:
		return
	var offset := _skel.get_bone_rest(child).origin
	if offset != e.offset:
		e.offset = offset
		e.axis = offset.normalized() if offset.length_squared() >= 1e-12 else Vector3.ZERO
	if e.axis == Vector3.ZERO:
		return
	e.plain = plain
	var l := 1.0 if plain else e.along
	var w := 1.0 if plain else e.across
	_scale_mesh(bone, e.axis, l, w)
	# Descendants outside the chain: the position scaled in the parent's space and the mesh
	# scaled like the stretched bone's, with the axis taken to each one's space.
	for i in e.follow.size():
		var p := e.follow_parent[i]
		var parent_axis := e.axis if p < 0 else e.follow_axis[p]
		var b := e.follow[i]
		var current := _skel.get_bone_pose_position(b)
		if not current.is_equal_approx(e.written[i]):
			e.base[i] = current
		var base := e.base[i]
		var pos := base * w + parent_axis * ((l - w) * parent_axis.dot(base))
		_skel.set_bone_pose_position(b, pos)
		e.written[i] = pos
		var axis := _skel.get_bone_pose_rotation(b).inverse() * parent_axis
		e.follow_axis[i] = axis
		_scale_mesh(b, axis, l, w)


# Scales the mesh of [param bone] by [param along] on [param axis] (unit, in the bone's space)
# and by [param across] around it: in its skin scale if the axis is one of the bone's own, in
# its bind poses otherwise.
func _scale_mesh(bone: int, axis: Vector3, along: float, across: float) -> void:
	var k := -1
	if use_skin_scale:
		if absf(axis.x) >= AXIS_ALIGNED:
			k = 0
		elif absf(axis.y) >= AXIS_ALIGNED:
			k = 1
		elif absf(axis.z) >= AXIS_ALIGNED:
			k = 2
	if k >= 0:
		if _where[bone] == _IN_BINDS:
			_set_binds(bone, Basis.IDENTITY)
		_where[bone] = _IN_SKIN_SCALE
		var skin_scale := Vector3(across, across, across)
		skin_scale[k] = along
		# Compared with the skeleton's, not with what was last written: something else may have
		# reset it (Skeleton3D.reset_bone_poses(true), a RetargetModifier3D that copies it).
		if _skel.get_bone_skin_scale(bone) != skin_scale:
			_skel.set_bone_skin_scale(bone, skin_scale)
		return
	if _where[bone] == _IN_SKIN_SCALE:
		_skel.set_bone_skin_scale(bone, Vector3.ONE)
	_where[bone] = _IN_BINDS
	var d := along - across
	_set_binds(bone, Basis(Vector3(across, 0, 0) + axis * d * axis.x,
		Vector3(0, across, 0) + axis * d * axis.y, Vector3(0, 0, across) + axis * d * axis.z))


func _set_binds(bone: int, scale: Basis) -> void:
	var before: Basis = _applied.get(bone, Basis.IDENTITY)
	if before.is_equal_approx(scale):
		return
	if not _skins_read:
		_read_skins()
	_applied[bone] = scale
	var xform := Transform3D(scale, Vector3())
	for k in _skins.size():
		var bones: PackedInt32Array = _bind_bones[k]
		var binds: Array = _rest_binds[k]
		for i in bones.size():
			if bones[i] == bone:
				_skins[k].set_bind_pose(i, xform * (binds[i] as Transform3D))
#endregion


# The stretch of one bone, with what is read once per skeleton version instead of every frame.
class _Entry:
	var child := -1
	var version := -1                        # Skeleton3D.get_version() of `follow`
	var along := 1.0
	var across := 1.0
	var plain := true                        # the mesh is as it came (nothing to undo)
	var offset := Vector3.INF                # rest position of `child` the axis comes from
	var axis := Vector3.ZERO                 # towards `child` in the bone's space (unit)
	# Descendants of the bone outside the chain (twist bones), parents first.
	var follow := PackedInt32Array()
	var follow_parent := PackedInt32Array()  # index in `follow` of each one's parent; -1: the bone
	var follow_axis := PackedVector3Array()  # the axis in each one's space this frame
	var base := PackedVector3Array()         # local position before writing it
	var written := PackedVector3Array()      # local position written


	func find_followers(skel: Skeleton3D, bone: int) -> void:
		follow.clear()
		follow_parent.clear()
		for c in skel.get_bone_children(bone):
			if c != child:
				_add(skel, c, -1)
		follow_axis.resize(follow.size())
		base.resize(follow.size())
		written.resize(follow.size())
		written.fill(Vector3.INF)


	func _add(skel: Skeleton3D, bone: int, parent: int) -> void:
		var index := follow.size()
		follow.append(bone)
		follow_parent.append(parent)
		for c in skel.get_bone_children(bone):
			_add(skel, c, index)
