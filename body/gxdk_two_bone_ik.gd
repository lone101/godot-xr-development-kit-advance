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
## IK analítica de dos huesos (brazo y antebrazo, o muslo y pierna) en espacio del esqueleto
## (DEC-108).
##
## No supone hacia qué eje local apuntan los huesos: gira cada uno para que su hijo (en la
## posición de reposo) quede donde toca, así que vale para esqueletos de Blender, de Mixamo
## o retargeteados en Godot. Se llama desde [code]_process_modification()[/code] de un
## [SkeletonModifier3D].


#region Public functions
## Largos en reposo de [param root] a [param mid] y de [param mid] a [param tip].
static func lengths(skel: Skeleton3D, root: int, mid: int, tip: int) -> Vector2:
	var r := skel.get_bone_global_rest(root).origin
	var m := skel.get_bone_global_rest(mid).origin
	var p := skel.get_bone_global_rest(tip).origin
	return Vector2(r.distance_to(m), m.distance_to(p))


## Coloca [param root] y [param mid] para que [param tip] llegue a [param target]; la
## articulación se dobla hacia [param pole]. Si el objetivo queda fuera de alcance: primero, si
## [param drag_root], la raíz se desliza hacia él hasta [param max_slide] (hombro que acompaña al
## brazo); después los dos huesos se estiran a lo largo hasta [param max_stretch] (1 = nada); lo
## que falte, la punta se queda corta. Devuelve dónde queda la punta.
## [param lengthen]: los dos huesos ya van alargados a lo largo en esa proporción (sin engordar);
## [param length] debe venir multiplicado por ella.
static func solve(skel: Skeleton3D, root: int, mid: int, tip: int, length: Vector2,
		target: Vector3, pole: Vector3, drag_root: bool, max_slide := INF,
		max_stretch := 1.0, lengthen := 1.0) -> Vector3:
	var a := length.x
	var b := length.y
	var base := skel.get_bone_global_pose(root)
	var origin := base.origin
	var v := target - origin
	if v.length_squared() < 1e-10:
		return origin
	var k := 1.0
	var reach := (a + b) * 0.9995
	if v.length() > reach:
		if drag_root:
			origin += v.normalized() * minf(v.length() - reach, max_slide)
			v = target - origin
		if v.length() > reach:
			k = minf(v.length() / reach, maxf(max_stretch, 1.0))
			a *= k
			b *= k
			reach *= k
			if v.length() > reach:
				target = origin + v.normalized() * reach
	v = target - origin
	var d := clampf(v.length(), absf(a - b) + 0.001 * (a + b), reach)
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


## Gira [param bone] (con rotación mínima) para que su hijo [param child] quede en [param to],
## con el hueso en [param from]. Con [param stretch] != 1 el hueso se alarga solo en esa
## dirección.
static func aim_bone(skel: Skeleton3D, bone: int, child: int, from: Vector3, to: Vector3,
		stretch := 1.0) -> void:
	var g := skel.get_bone_global_pose(bone)
	var bas := g.basis.orthonormalized()
	var current := (bas * skel.get_bone_rest(child).origin).normalized()
	var wanted := (to - from).normalized()
	if current.dot(wanted) < 0.99999:
		bas = Basis(_minimal_rotation(current, wanted)) * bas
	if not is_equal_approx(stretch, 1.0):
		var f := stretch - 1.0
		bas = Basis(bas.x + wanted * f * wanted.dot(bas.x),
			bas.y + wanted * f * wanted.dot(bas.y),
			bas.z + wanted * f * wanted.dot(bas.z))
	skel.set_bone_global_pose(bone, Transform3D(bas, from))
#endregion


#region Private functions
static func _minimal_rotation(from: Vector3, to: Vector3) -> Quaternion:
	if from.dot(to) < -0.9999:
		var axis := from.cross(Vector3.RIGHT if absf(from.x) < 0.9 else Vector3.UP).normalized()
		return Quaternion(axis, PI)
	return Quaternion(from, to)
#endregion
