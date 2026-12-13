#-------------------------------------------------------------------------------
# legacy_avatar_hand.gd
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

# Copy of the two GXDKAvatarCollisionHand functions that fork issue #85 changed, as they were
# before it, as static functions on the hand: get_live_palm_frame() built its joint list every
# call and set_avatar_shapes() wrote every shape's transform every frame. test_body_caches
# compares the first with the current one and times the second against it.
extends RefCounted


static func get_live_palm_frame(hand: GXDKAvatarCollisionHand) -> Variant:
	var tracker := hand.get_hand_tracker()
	var origin := hand.get_parent() as Node3D
	if tracker == null or origin == null:
		return null
	var joints := [XRHandTracker.HAND_JOINT_WRIST,
		XRHandTracker.HAND_JOINT_MIDDLE_FINGER_PHALANX_PROXIMAL,
		XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL,
		XRHandTracker.HAND_JOINT_PINKY_FINGER_PHALANX_PROXIMAL]
	var to_local := hand.global_transform.affine_inverse() * origin.global_transform
	var p: Array[Vector3] = []
	for j in joints:
		if not (tracker.get_hand_joint_flags(j) & XRHandTracker.HAND_JOINT_FLAG_POSITION_VALID):
			return null
		p.append(to_local * tracker.get_hand_joint_transform(j).origin)
	return GXDKAvatarCollisionHand.palm_frame(p[0], p[1], p[2], p[3])


static func set_avatar_shapes(hand: GXDKAvatarCollisionHand, palm: Transform3D,
		palm_size: Vector3, phalanges: Array) -> void:
	if not hand.external_representation or Engine.is_editor_hint():
		return
	hand._set_gxdk_shapes_enabled(false)
	var shapes: Array[CollisionShape3D] = hand._avatar_shapes
	while shapes.size() < phalanges.size() + 1:
		var cs := CollisionShape3D.new()
		cs.name = "AvatarPalm" if shapes.is_empty() \
			else "AvatarPhalanx%d" % shapes.size()
		cs.shape = BoxShape3D.new() if shapes.is_empty() else CapsuleShape3D.new()
		cs.debug_color = hand.debug_color
		hand.add_child(cs, false, Node.INTERNAL_MODE_BACK)
		shapes.append(cs)
	# `disabled` and the size are only touched if they change: each change rebuilds the body's
	# shape in the physics server and, if it happens every frame, a fast hand goes through meshes.
	for i in shapes.size():
		var off := i > phalanges.size()
		if shapes[i].disabled != off:
			shapes[i].disabled = off
	var box := shapes[0].shape as BoxShape3D
	var dif := (box.size - palm_size).abs()
	if maxf(dif.x, maxf(dif.y, dif.z)) > 1e-3:
		box.size = palm_size
	shapes[0].transform = palm
	for i in phalanges.size():
		var a: Vector3 = phalanges[i][0]
		var b: Vector3 = phalanges[i][1]
		var r: float = phalanges[i][2]
		var axis := b - a
		var length := axis.length()
		if length < 1e-4:
			if not shapes[i + 1].disabled:
				shapes[i + 1].disabled = true
			continue
		var capsule := shapes[i + 1].shape as CapsuleShape3D
		# The resource is only changed if it really varies (changing it rebuilds the shape).
		if absf(capsule.radius - r) > 5e-4:
			capsule.radius = r
		if absf(capsule.height - (length + 2.0 * r)) > 1e-3:
			capsule.height = length + 2.0 * r
		var y := axis / length
		var x := y.cross(Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT).normalized()
		shapes[i + 1].transform = Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5)
