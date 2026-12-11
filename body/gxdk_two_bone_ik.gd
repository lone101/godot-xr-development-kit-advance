#-------------------------------------------------------------------------------
# gxdk_two_bone_ik.gd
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

class_name GXDKTwoBoneIK
extends RefCounted

## GXDK Two Bone IK
##
## Analytic two-bone IK (upper arm and forearm, or thigh and leg) in skeleton space.
##
## It does not assume which local axis the bones point along: it turns each one so its child (at
## its rest position) lands where it should, so it works for skeletons from Blender, Mixamo or
## retargeted in Godot. It is called from the [code]_process_modification()[/code] of a
## [SkeletonModifier3D].


#region Public functions
## Rest lengths from [param root] to [param mid] and from [param mid] to [param tip].
static func lengths(skel: Skeleton3D, root: int, mid: int, tip: int) -> Vector2:
	var r := skel.get_bone_global_rest(root).origin
	var m := skel.get_bone_global_rest(mid).origin
	var p := skel.get_bone_global_rest(tip).origin
	return Vector2(r.distance_to(m), m.distance_to(p))


## Places [param root] and [param mid] so [param tip] reaches [param target]; the joint bends
## towards [param pole]. If the target is out of reach: first, if [param drag_root], the root
## slides towards it up to [param max_slide] (a shoulder that goes with the arm); then both bones
## stretch lengthwise up to [param max_stretch] (1 = none); whatever is left, the tip stays
## short. Returns where the tip ends up.
## [param lengthen]: both bones are already lengthened in that proportion (without thickening);
## [param length] must come multiplied by it.
## [param softness] (0..0.5, 0 = none): from that fraction of the reach short of it, the chain
## is solved for a distance that only approaches the reach (exponentially), and the bones
## stretch by what is missing (up to [param max_stretch]; with 1 the tip stays a little short).
## Without it the joint snaps straight in the last centimetres before full extension.
static func solve(skel: Skeleton3D, root: int, mid: int, tip: int, length: Vector2,
		target: Vector3, pole: Vector3, drag_root: bool, max_slide := INF,
		max_stretch := 1.0, lengthen := 1.0, softness := 0.0) -> Vector3:
	var a := length.x
	var b := length.y
	var base := skel.get_bone_global_pose(root)
	var origin := base.origin
	var v := target - origin
	if v.length_squared() < 1e-10:
		return origin
	var reach := (a + b) * 0.9995
	if drag_root and v.length() > reach:
		origin += v.normalized() * minf(v.length() - reach, max_slide)
		v = target - origin
	# Distance the triangle is solved for, with the bones at their length.
	var dist := v.length()
	var solved := dist
	var soft_start := reach * (1.0 - clampf(softness, 0.0, 0.5))
	if softness > 0.0 and dist > soft_start:
		var span := reach - soft_start
		solved = soft_start + span * (1.0 - exp(-(dist - soft_start) / span))
	elif dist > reach:
		solved = reach
	var k := clampf(dist / solved, 1.0, maxf(max_stretch, 1.0))
	a *= k
	b *= k
	solved *= k
	if dist > solved:
		target = origin + v.normalized() * solved
	v = target - origin
	var d := clampf(v.length(), absf(a - b) + 0.001 * (a + b), (a + b) * 0.9995)
	var axis := v.normalized()
	var n := pole - axis * axis.dot(pole)
	if n.length_squared() < 1e-8:
		n = axis.cross(Vector3.RIGHT if absf(axis.x) < 0.9 else Vector3.UP)
	n = n.normalized()
	var cos_a := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
	var joint := origin + axis * (a * cos_a) + n * (a * sqrt(1.0 - cos_a * cos_a))
	aim_bone(skel, root, mid, origin, joint, k * lengthen)
	aim_bone(skel, mid, tip, joint, target, k * lengthen)
	return target


## Turns [param bone] (with minimal rotation) so its child [param child] lands at [param to],
## with the bone at [param from]. With [param stretch] != 1 the child is moved to [param to] and
## the bone's mesh lengthens in that direction ([GXDKBoneStretch]); the bone itself is not
## scaled, so the child and everything under it inherit no scale (no shear).
static func aim_bone(skel: Skeleton3D, bone: int, child: int, from: Vector3, to: Vector3,
		stretch := 1.0) -> void:
	var g := skel.get_bone_global_pose(bone)
	var bas := g.basis.orthonormalized()
	var current := (bas * skel.get_bone_rest(child).origin).normalized()
	var wanted := (to - from).normalized()
	if current.dot(wanted) < 0.99999:
		bas = Basis(_minimal_rotation(current, wanted)) * bas
	skel.set_bone_global_pose(bone, Transform3D(bas, from))
	if not is_equal_approx(stretch, 1.0):
		skel.set_bone_global_pose(child, Transform3D(skel.get_bone_global_pose(child).basis, to))
	GXDKBoneStretch.set_stretch(skel, bone, child, stretch)
#endregion


#region Private functions
static func _minimal_rotation(from: Vector3, to: Vector3) -> Quaternion:
	if from.dot(to) < -0.9999:
		var axis := from.cross(Vector3.RIGHT if absf(from.x) < 0.9 else Vector3.UP).normalized()
		return Quaternion(axis, PI)
	return Quaternion(from, to)
#endregion
