#-------------------------------------------------------------------------------
# legacy_bone_stretch.gd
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

# Copy of GXDKBoneStretch as it was before fork issue #86 (bone skin scale): every stretch goes
# into the bind poses of duplicated skins. test_bone_stretch compares the current class with it
# and times both.
extends RefCounted

## GXDK Bone Stretch
##
## Lengthens or narrows a bone's mesh without scaling the bone, so its children inherit nothing.
##
## A [Skeleton3D] bone pose holds a position, a rotation and a scale, but no shear. A bone scaled
## non-uniformly (an arm lengthened without thickening it) passes that scale on to its children,
## and a child turned against it (a bent wrist) comes out sheared: the hand and its fingers skew,
## and [method Skeleton3D.set_bone_global_pose] can't undo it.[br]
## Here the bone keeps an orthonormal pose and the scale goes into the skin instead: the bind
## poses of the bone and of the descendants that hang from it outside its chain (twist bones),
## whose positions are scaled too. The mesh looks the same as with a scaled bone; the next bone
## of the chain (placed by whoever calls) and everything under it keep their shape.[br]
## There is one per skeleton, created on the first stretch. It duplicates the skins of the meshes
## of the skeleton (two instances of a model do not share theirs); [method rest_skin] gives the
## skin with the bind poses as they came.


#region Private variables
const _META := &"_gxdk_legacy_bone_stretch"
const _REST_SKIN_META := &"_gxdk_legacy_rest_skin"

var _skel: Skeleton3D
var _skins: Array[Skin] = []
var _rest_binds: Array = []        # per skin: Array of Transform3D as imported
var _bind_bones: Array = []        # per skin: PackedInt32Array, bone of each bind
var _stretch := {}                 # bone -> [child, along, across]
var _applied := {}                 # bone -> Basis in its bind poses
var _written := {}                 # bone -> local position written
var _base := {}                    # bone -> local position before writing it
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
	if s and s._stretch.has(bone):
		s._update(bone, (s._stretch[bone] as Array)[0], 1.0, 1.0)


## Scale of [param bone]'s mesh: Vector2(along, across); (1, 1) if it is not stretched.
static func get_stretch(skel: Skeleton3D, bone: int) -> Vector2:
	var s := _of(skel, false)
	if not s or not s._stretch.has(bone):
		return Vector2.ONE
	var e: Array = s._stretch[bone]
	return Vector2(e[1], e[2])


## The skin [param skin] was duplicated from, with the bind poses as they came (to measure the
## mesh at rest); [param skin] itself if it was not.
static func rest_skin(skin: Skin) -> Skin:
	if skin and skin.has_meta(_REST_SKIN_META):
		return skin.get_meta(_REST_SKIN_META) as Skin
	return skin
#endregion


#region Private functions
static func _of(skel: Skeleton3D, create: bool) -> RefCounted:
	if skel.has_meta(_META):
		return skel.get_meta(_META) as RefCounted
	if not create or Engine.is_editor_hint():
		return null
	var s: RefCounted = (load("res://tests/bone_stretch/legacy_bone_stretch.gd") as GDScript).new()
	s._setup(skel)
	skel.set_meta(_META, s)
	return s


# Duplicates the skins of the meshes deformed by the skeleton and reads their binds.
func _setup(skel: Skeleton3D) -> void:
	_skel = skel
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
	var e: Array = _stretch.get(bone, [child, 1.0, 1.0])
	e[0] = child
	if along > 0.0:
		e[1] = along
	if across > 0.0:
		e[2] = across
	_stretch[bone] = e
	var axis := _skel.get_bone_rest(child).origin
	if axis.length_squared() < 1e-12:
		return
	axis = axis.normalized()
	var d: float = e[1] - e[2]
	var w: float = e[2]
	# Scale in the bone's space: `along` on the axis towards the child, `across` around it.
	var scale := Basis(Vector3(w, 0, 0) + axis * d * axis.x, Vector3(0, w, 0) + axis * d * axis.y,
		Vector3(0, 0, w) + axis * d * axis.z)
	_set_binds(bone, scale)
	for c in _skel.get_bone_children(bone):
		if c != child:
			_follow(c, Basis(), scale)


# Descendant [param bone] outside the chain: its position scaled in its parent's space
# ([param parent_turn] from the stretched bone) and its mesh scaled like the stretched bone's.
func _follow(bone: int, parent_turn: Basis, scale: Basis) -> void:
	var current := _skel.get_bone_pose_position(bone)
	if not (_written.has(bone) and current.is_equal_approx(_written[bone])):
		_base[bone] = current
	var in_parent := parent_turn.inverse() * scale * parent_turn
	var pos: Vector3 = in_parent * (_base[bone] as Vector3)
	_skel.set_bone_pose_position(bone, pos)
	_written[bone] = pos
	var turn := parent_turn * Basis(_skel.get_bone_pose_rotation(bone))
	_set_binds(bone, turn.inverse() * scale * turn)
	for c in _skel.get_bone_children(bone):
		_follow(c, turn, scale)


func _set_binds(bone: int, scale: Basis) -> void:
	var before: Basis = _applied.get(bone, Basis())
	if before.is_equal_approx(scale):
		return
	_applied[bone] = scale
	var xform := Transform3D(scale, Vector3())
	for k in _skins.size():
		var bones: PackedInt32Array = _bind_bones[k]
		var binds: Array = _rest_binds[k]
		for i in bones.size():
			if bones[i] == bone:
				_skins[k].set_bind_pose(i, xform * (binds[i] as Transform3D))
#endregion
