#-------------------------------------------------------------------------------
# gxdk_finger_copy.gd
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

class_name GXDKFingerCopy
extends RefCounted

## GXDK Finger Copy
##
## How [GXDKArmsModifier3D] copies the fingers of a GXDK hand onto an avatar's.
##
## Each phalanx of the avatar is copied from the GXDK one in one of two ways, blended per finger
## by [method GXDKHandProfile.get_rest_relative]:[br]
## - [b]by direction[/b] (0, the default): it turns the minimum to point, relative to the avatar's
##   palm, where the GXDK one points relative to its own. How it is turned about itself is left
##   as the model has it.[br]
## - [b]from rest[/b] (1): it turns from its own rest as the GXDK one turns from its rest,
##   relative to each palm and to the phalanx's own direction at rest, twist included (a twist of
##   the GXDK phalanx about itself is a twist of the avatar's about itself). A thumb that rests
##   far from the GXDK one then moves as much as the GXDK one, instead of turning a lot to point
##   the same way and dragging the skin of its base.[br]
## Then each phalanx turns about itself by the profile's roll and, on the thumb's metacarpal
## copied by direction, by the twist of the GXDK thumb's pose
## ([member GXDKFingerPoses.thumb_metacarpal_twist]), which a direction does not carry. Only
## static functions: the arms modifier keeps the state, including the constant part of the copy
## from rest ([method rest_table]), computed once per GXDK hand skeleton.


#region Public functions
## Indices in the GXDK hand [param g] for side [param s]: [hand, middle, index, little] and one
## chain per finger ([constant GXDKArmsModifier3D.GXDK_FINGERS]; empty if a bone is missing).
## Empty if it is not a GXDK humanoid hand.
static func gxdk_indices(g: Skeleton3D, s: int) -> Array:
	var prefix := "Left" if s == 0 else "Right"
	var r := []
	for n in ["Hand", "MiddleProximal", "IndexProximal", "LittleProximal"]:
		var i := g.find_bone(prefix + n)
		if i < 0:
			return []
		r.append(i)
	for bone_names: Array in GXDKArmsModifier3D.GXDK_FINGERS:
		var chain := PackedInt32Array()
		for n: String in bone_names:
			var i := g.find_bone(prefix + n)
			if i < 0:
				chain.clear()
				break
			chain.append(i)
		r.append(chain)
	return r


## The palm frame of the GXDK hand [param g] ([param idx]: [method gxdk_indices]), in its
## current pose or at rest.
static func gxdk_palm(g: Skeleton3D, idx: Array, rest := false) -> Transform3D:
	if rest:
		return GXDKAvatarCollisionHand.palm_frame(g.get_bone_global_rest(idx[0]).origin,
			g.get_bone_global_rest(idx[1]).origin, g.get_bone_global_rest(idx[2]).origin,
			g.get_bone_global_rest(idx[3]).origin)
	return GXDKAvatarCollisionHand.palm_frame(g.get_bone_global_pose(idx[0]).origin,
		g.get_bone_global_pose(idx[1]).origin, g.get_bone_global_pose(idx[2]).origin,
		g.get_bone_global_pose(idx[3]).origin)


## Thumb twist of the pose the GXDK hand of [param hand] has: that of the finger poses it carries
## or else that of its [GXDKControllerFingersModifier3D] (none with hand tracking).
static func thumb_twist(hand: GXDKAvatarCollisionHand) -> float:
	if hand.get_is_hand_tracking():
		return 0.0
	var p := hand.get_current_finger_poses()
	if p:
		return p.thumb_metacarpal_twist if p.thumb_enabled else 0.0
	var m := hand.get_controller_fingers_modifier()
	return m.get_thumb_twist() if m else 0.0


## Angle (radians) between the base phalanx [param chain] of an avatar and the GXDK one
## [param gxdk_chain], at rest, each relative to its palm at rest ([param palm_a],
## [param palm_g]).
static func rest_offset(skel: Skeleton3D, chain: PackedInt32Array, palm_a: Transform3D,
		g: Skeleton3D, gxdk_chain: PackedInt32Array, palm_g: Transform3D) -> float:
	if chain.size() < 2 or gxdk_chain.size() < 2:
		return 0.0
	var dg := g.get_bone_global_rest(gxdk_chain[1]).origin \
		- g.get_bone_global_rest(gxdk_chain[0]).origin
	var da := skel.get_bone_global_rest(chain[1]).origin \
		- skel.get_bone_global_rest(chain[0]).origin
	return (palm_g.basis.orthonormalized().inverse() * dg).angle_to(
		palm_a.basis.orthonormalized().inverse() * da)


## The constant part of the copy from rest of [method aim] (the parameters are the same): per
## chain and phalanx, the GXDK bone it follows and the turns of both rests, and the rotation of
## both palms at rest. It depends only on the rest poses of [param skel] and [param g]: compute
## it again if either skeleton changes.
static func rest_table(skel: Skeleton3D, g: Skeleton3D, idx: Array, chains: Array,
		chain_finger: Array, tip_local: Array, rest_palm: Transform3D) -> Array:
	var palm_g := gxdk_palm(g, idx, true).basis.get_rotation_quaternion()
	var palm_a := rest_palm.basis.get_rotation_quaternion()
	var phalanges := []
	for c in chains.size():
		var chain: PackedInt32Array = chains[c]
		var cg: PackedInt32Array = idx[4 + chain_finger[c]]
		var per_phalanx := []
		for k in chain.size() if not cg.is_empty() else 0:
			var kg := mini(k, cg.size() - 2)
			var g_rest := g.get_bone_global_rest(cg[kg])
			var a_rest := skel.get_bone_global_rest(chain[k])
			var dir_g := palm_g.inverse() * (g.get_bone_global_rest(cg[kg + 1]).origin
				- g_rest.origin)
			var dir_a := palm_a.inverse() * ((skel.get_bone_global_rest(chain[k + 1]).origin
				- a_rest.origin) if k + 1 < chain.size()
				else a_rest.basis.orthonormalized() * (tip_local[c] as Vector3))
			var align := Quaternion()
			if dir_g.length_squared() > 1e-12 and dir_a.length_squared() > 1e-12:
				align = Quaternion(dir_g.normalized(), dir_a.normalized())
			# GXDK bone, its rest turn inverted, the turn between both rest directions and its
			# inverse, the avatar bone's rest turn.
			per_phalanx.append([cg[kg], g_rest.basis.get_rotation_quaternion().inverse(), align,
				align.inverse(), a_rest.basis.get_rotation_quaternion()])
		phalanges.append(per_phalanx)
	return [palm_g, palm_a.inverse(), phalanges]


## Copies the fingers of side [param s] of the GXDK hand [param g] ([param idx]:
## [method gxdk_indices]) onto [param skel] (see the class description). [param chains],
## [param chain_finger] and [param tip_local]: the avatar's finger chains of that side, the finger
## of each one and its tip in the last phalanx's space. [param palm] and [param rest_palm]: the
## avatar's palm now and at rest. [param twist]: the GXDK thumb pose's twist. [param rest]: the
## [method rest_table] of these skeletons, if the caller keeps it (empty = computed here when the
## profile copies from rest).
static func aim(skel: Skeleton3D, s: int, g: Skeleton3D, idx: Array, chains: Array,
		chain_finger: Array, tip_local: Array, palm: Transform3D, rest_palm: Transform3D,
		profile: GXDKHandProfile, twist := 0.0, rest: Array = []) -> void:
	var frame_g := gxdk_palm(g, idx)
	# From GXDK skeleton directions to avatar skeleton directions.
	var to_avatar := palm.basis * frame_g.basis.inverse()
	var rolled := profile != null and profile.has_roll()
	# From a GXDK bone's turn from its rest to the avatar's, through both palms: now, and at rest.
	var relative := profile != null and (profile.get_rest_relative(0) > 0.0
		or profile.get_rest_relative(1) > 0.0)
	var palm_g_now := Quaternion()     # inverted
	var palm_a_now := Quaternion()
	if relative:
		if rest.is_empty():
			rest = rest_table(skel, g, idx, chains, chain_finger, tip_local, rest_palm)
		palm_g_now = frame_g.basis.get_rotation_quaternion().inverse()
		palm_a_now = palm.basis.get_rotation_quaternion()
	var side_sign := 1.0 if s == 1 else -1.0
	for c in chains.size():
		var chain: PackedInt32Array = chains[c]
		var finger: int = chain_finger[c]
		var cg: PackedInt32Array = idx[4 + finger]
		if cg.is_empty():
			continue
		var roll := profile.get_roll(finger, s) if rolled else Vector3.ZERO
		var w := profile.get_rest_relative(finger) if relative else 0.0
		# The twist a direction does not carry; the turn from rest carries it.
		if finger == 0 and absf(twist) > 1e-6:
			roll.x -= twist * side_sign * (1.0 - w)
		var n := chain.size()
		for k in n:
			var kg := mini(k, cg.size() - 2)
			var toward := to_avatar * (g.get_bone_global_pose(cg[kg + 1]).origin
				- g.get_bone_global_pose(cg[kg]).origin)
			var t := skel.get_bone_global_pose(chain[k])
			var now: Vector3 = (skel.get_bone_global_pose(chain[k + 1]).origin - t.origin) \
				if k + 1 < n else t.basis * (tip_local[c] as Vector3)
			if toward.length_squared() < 1e-12 or now.length_squared() < 1e-12:
				continue
			var turn := Basis(Quaternion(now.normalized(), toward.normalized()))
			var axis := toward.normalized()
			if w > 0.0:
				var q_now := t.basis.get_rotation_quaternion()
				var q_rest := _from_rest(g, rest[2][c][k], rest, palm_g_now, palm_a_now)
				var q := (turn.get_rotation_quaternion() * q_now).slerp(q_rest, w)
				turn = Basis(q * q_now.inverse())
				axis = (turn * now).normalized()
			# Rolled before the next phalanx is aimed, which then points where it should again.
			if k < 3 and absf(roll[k]) > 1e-5:
				turn = Basis(axis, roll[k]) * turn
			rotate_bone_global(skel, chain[k], turn)


## Rotation (skeleton space) of an avatar phalanx turned from its rest as its GXDK phalanx turns
## from its own: the GXDK turn, in its palm's frame, is carried to the avatar's palm through the
## turn from the GXDK phalanx's rest direction to the avatar's (so its twist stays a twist).
## [param e]: the phalanx's entry in [param rest] ([method rest_table]); [param palm_g_now]
## (inverted) and [param palm_a_now]: the rotations of both palms now.
static func _from_rest(g: Skeleton3D, e: Array, rest: Array, palm_g_now: Quaternion,
		palm_a_now: Quaternion) -> Quaternion:
	var turn_g := palm_g_now * g.get_bone_global_pose(e[0]).basis.get_rotation_quaternion() \
		* (e[1] as Quaternion) * (rest[0] as Quaternion)
	return palm_a_now * (e[2] as Quaternion) * turn_g * (e[3] as Quaternion) \
		* (rest[1] as Quaternion) * (e[4] as Quaternion)


## Turns bone [param bone] (a finger) by [param turn] in skeleton space setting only its local
## rotation. With the avatar's arm lengthened (non-uniform scale) the global pose
## inherits a numeric error and [code]set_bone_global_pose[/code] can't turn it into a
## quaternion: "must be normalized" shows up, the finger falls to identity (jumps) and the log
## fills every frame (it happened when grabbing something with the arm stretched).
static func rotate_bone_global(skel: Skeleton3D, bone: int, turn: Basis) -> void:
	var parent := skel.get_bone_parent(bone)
	var parent_basis := skel.get_bone_global_pose(parent).basis if parent >= 0 else Basis()
	var local := parent_basis.inverse() * (turn * skel.get_bone_global_pose(bone).basis)
	skel.set_bone_pose_rotation(bone, local.get_rotation_quaternion())
#endregion
