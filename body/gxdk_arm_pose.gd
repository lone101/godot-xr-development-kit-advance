#-------------------------------------------------------------------------------
# gxdk_arm_pose.gd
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

class_name GXDKArmPose
extends RefCounted

## GXDK Arm Pose
##
## Where an arm's elbow points, how far its shoulder follows the hand and how much the hand is
## twisted over the forearm (step 2 of [GXDKArmsModifier3D]). Everything is static vector math,
## without allocations: the modifier calls it for each arm every frame.


#region Constants
## The only direction (shoulder→hand, in the avatar's frame: x out, y up, z forwards) where
## [method elbow_pole] is undefined with some follow: straight behind the shoulder, a little
## inwards and up, where an arm does not reach.
const ELBOW_SINGULAR := Vector3(-0.337, 0.174, -0.925)
#endregion


#region Public functions
## Where the elbow of an arm whose hand is at [param to] from the shoulder points, with the
## avatar's axes [param outward], [param up] and [param forward]. With [param follow] 0,
## [param elbow_direction] (in the avatar's frame). With 1, the sum of two
## directions across the shoulder→hand line: [param elbow_direction] bent towards where an arm's
## elbow goes for that hand (hanging, backwards; overhead, outwards; across the chest, forwards,
## out of the torso; behind the back, up and back), and a field that turns smoothly around the
## shoulder and only vanishes at [constant ELBOW_SINGULAR]. The first one alone lines up with the
## hand somewhere an arm reaches, and there the elbow flips; the field weighs a bit more than it
## (its length is at most 1), so the sum never vanishes where the hand can be.
static func elbow_pole(elbow_direction: Vector3, follow: float, to: Vector3, outward: Vector3,
		up: Vector3, forward: Vector3) -> Vector3:
	var base := outward * elbow_direction.x + up * elbow_direction.y + forward * elbow_direction.z
	if follow <= 0.0 or to.length_squared() < 1e-10:
		return base
	to = to.normalized()
	var raised := maxf(up.dot(to), 0.0)
	var lowered := maxf(-up.dot(to), 0.0)
	var behind := maxf(-forward.dot(to), 0.0)
	var across := maxf(-outward.dot(to), 0.0)
	var sideways := maxf(outward.dot(to), 0.0)
	var x := elbow_direction.x
	x += -x * 0.8 * sideways + 0.5 * raised + 0.6 * behind
	var y := elbow_direction.y * (1.0 - minf(0.6 * lowered + 0.8 * raised, 0.9)) \
		+ 2.0 * behind * lowered
	var z := elbow_direction.z + 1.3 * across
	var bent := outward * x + up * y + forward * z
	var size := maxf(bent.length(), 1e-6)
	bent = (bent - to * to.dot(bent)) / size
	# Field across the line with a single zero, at `s`: w * (1 - s·d) + (s - d) * (w·d), with w
	# the elbow direction across s (where the hand is in front, it points along w).
	var s := (outward * ELBOW_SINGULAR.x + up * ELBOW_SINGULAR.y
		+ forward * ELBOW_SINGULAR.z).normalized()
	var w := base - s * s.dot(base)
	w = w.normalized() if w.length_squared() > 1e-8 else -up
	var field := w * (1.0 - s.dot(to)) + (s - to) * w.dot(to)
	if field.length_squared() > 1e-12:
		field = field.normalized()
	return base.lerp((field * 1.05 + bent) * base.length(), follow)


## Moves the shoulder of the arm [param upper_arm] (skeleton space) for a hand at
## [param target]: up to [param raise] up with the hand overhead, and up to [param reach]
## towards it as the arm nears its full length [param arm_length]. Turns the model's shoulder
## bone [param clavicle] if the upper arm hangs from it (-1 if not), or moves the upper arm's
## root.
static func follow_shoulder(skel: Skeleton3D, clavicle: int, upper_arm: int, target: Vector3,
		arm_length: float, up: Vector3, raise: float, reach: float) -> void:
	if raise <= 0.0 and reach <= 0.0:
		return
	var g := skel.get_bone_global_pose(upper_arm)
	var to := target - g.origin
	var dist := to.length()
	if dist < 1e-6:
		return
	var dir := to / dist
	var offset := up * raise * smoothstep(0.2, 0.9, up.dot(dir)) \
		+ dir * reach * smoothstep(0.8, 1.0, dist / maxf(arm_length, 1e-6))
	if offset.length_squared() < 1e-12:
		return
	if clavicle >= 0:
		var c := skel.get_bone_global_pose(clavicle)
		GXDKTwoBoneIK.aim_bone(skel, clavicle, upper_arm, c.origin, g.origin + offset)
	else:
		skel.set_bone_global_pose(upper_arm, Transform3D(g.basis, g.origin + offset))


## Turns the forearm [param lower_arm] about its own axis by [param share] of the twist
## [param hand_basis] has relative to the hand bone's rest over it, up to [param limit] (rad).
## The twist is followed on from [param previous] (it may pass half a turn without flipping) and
## folded back past three quarters of a turn; returns it, for the next frame. The hand's final
## pose does not change (it is set afterwards in skeleton space); only the wrist stops twisting.
static func share_twist(skel: Skeleton3D, lower_arm: int, hand_bone: int, hand_basis: Basis,
		previous: float, share: float, limit: float) -> float:
	if share <= 0.0:
		return previous
	var g := skel.get_bone_global_pose(lower_arm)
	var ba := g.basis.orthonormalized()
	var rest := skel.get_bone_rest(hand_bone)
	var axis := (ba * rest.origin).normalized()
	var neutral := ba * rest.basis.orthonormalized()
	var q := (hand_basis * neutral.inverse()).get_rotation_quaternion()
	var twist := wrapf(2.0 * atan2(Vector3(q.x, q.y, q.z).dot(axis), q.w), -PI, PI)
	twist = previous + angle_difference(previous, twist)
	if absf(twist) > 1.5 * PI:
		twist = wrapf(twist, -PI, PI)
	var turn := clampf(twist * share, -limit, limit)
	# On the non-orthonormalised basis: the lengthening goes along `axis` and is kept.
	skel.set_bone_global_pose(lower_arm, Transform3D(Basis(axis, turn) * g.basis, g.origin))
	return twist


## Yaw of a basis (where -Z faces) around [param up], as an angle of
## [code]Basis(UP, a)[/code].
static func yaw_of(b: Basis, up: Vector3) -> float:
	var f := -b.z
	f -= up * up.dot(f)
	if f.length_squared() < 1e-6:
		f = b.y if b.y.dot(up) < 0.0 else -b.y   # facing up or down: the crown is used
		f -= up * up.dot(f)
	return atan2(-f.x, -f.z)
#endregion
