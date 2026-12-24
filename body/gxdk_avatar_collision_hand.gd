#-------------------------------------------------------------------------------
# gxdk_avatar_collision_hand.gd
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

@tool
class_name GXDKAvatarCollisionHand
extends GXDKCollisionHand

## GXDK Avatar Collision Hand
##
## [GXDKCollisionHand] that can give up its look to an avatar (arms or full body).
##
## It inherits the GXDK hand without touching the core: physics, collision, grabbing
## ([GXDKPickup]), pointer and button signals are still GXDK's. It adds:[br]
## - [member external_representation]: hides GXDK's hand mesh and ghost hand because another
##   model draws them ([GXDKPlayerAvatar] sets it in game), with
##   [method GXDKCollisionHand.set_visuals_hidden_by]: [code]show_hand_mesh[/code] and
##   [code]enable_ghost_hand[/code] are not written, so what the game sets there is kept.[br]
## - [method get_palm_frame]: where the GXDK hand's palm falls in this hand's space, so the
##   avatar's hand is placed where the collisions are.[br]
## - [method get_live_palm_frame]: the same frame taken from the hand tracking joints, if there
##   is data.[br]
## - [method get_finger_curl]: trigger and grip (0..1) to close the avatar's fingers.[br]
## - [member forearm]: if it has one ([GXDKForearmCollision]), the hand's target moves by what
##   the forearm was held back when colliding, so the avatar's arm goes through nothing.[br]
## - [method set_avatar_shapes]: while the avatar rules, the GXDK phalanges (those of its generic
##   hand) are turned off and the hand collides with the avatar's palm and fingers, which
##   [GXDKArmsModifier3D] sets every frame; so the visible fingers do not go into walls. A shape
##   is only written when it moves more than [constant SHAPE_MOVE_THRESHOLD] or turns more than
##   [constant SHAPE_TURN_THRESHOLD] (KIT-49). The GXDK palm stays: it falls where the avatar's
##   does and, as it barely changes, keeps continuous collision (without it, a hand at more than
##   ~10 m/s goes through single-sided meshes).[br]
## - [method get_hand_skeleton]: the GXDK hand's skeleton (hidden but alive), from which the
##   avatar copies the fingers: hand tracking, trigger and grip, and the finger poses of
##   [GXDKGrabPoint]s.[br]
## - [method attach_palm_to] / [method detach_palm]: leaves the palm on a handle, knob or pull
##   while it is held (a GXDK target override), for custom grabs that do not go through
##   [GXDKPickup]. Whoever moves the piece must read the controller with
##   [method get_tracked_transform], not the hand.[br]
## - [member hand_covered]: a piece wraps the hand (a glove, a casing). The GXDK mesh is
##   hidden and the avatar shrinks its hand inside ([GXDKArmsModifier3D]); collision and grabbing
##   do not change. [method is_holding] says whether the hand holds something or is attached.[br]
## - [member forearm_guide]: a rigid piece that carries the hand and the forearm (a weapon or a
##   tool mounted on the arm) gives where the wrist goes and where the forearm points;
##   [GXDKArmsModifier3D] puts them there instead of solving the elbow freely.[br]
## - [member forearm_thickness]: the piece that wraps the forearm asks to narrow it so it does
##   not poke out.


#region Signals
## Emitted when switching from the GXDK hand to the avatar's or back.
signal representation_changed(external: bool)
#endregion


#region Constants
## An avatar shape ([method set_avatar_shapes]) is only moved if it moves more than this
## (metres) or turns more than [constant SHAPE_TURN_THRESHOLD]: every write rebuilds the body's
## compound shape in the physics server, even with the same value (KIT-49).
const SHAPE_MOVE_THRESHOLD := 0.0005
## Turn (radians, 0.5 degrees) below which an avatar shape is not written (see
## [constant SHAPE_MOVE_THRESHOLD]).
const SHAPE_TURN_THRESHOLD := 0.008726646259971648
# Between two orthonormal bases turned by an angle a, the sum of the squared differences of their
# columns is 8 sin²(a / 2): this is that of SHAPE_TURN_THRESHOLD (precise near 0, no acos).
const _SHAPE_TURN_CHORD := 0.00015230774331484508
const _SHAPE_MOVE_SQUARED := SHAPE_MOVE_THRESHOLD * SHAPE_MOVE_THRESHOLD
# The joints of the palm frame (get_live_palm_frame()): wrist, middle, index and little.
const _PALM_JOINTS: Array[int] = [XRHandTracker.HAND_JOINT_WRIST,
	XRHandTracker.HAND_JOINT_MIDDLE_FINGER_PHALANX_PROXIMAL,
	XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL,
	XRHandTracker.HAND_JOINT_PINKY_FINGER_PHALANX_PROXIMAL]
#endregion


#region Export variables
## If true, another model draws this hand: GXDK's mesh and ghost hand are hidden (collision and
## grabbing do not change).
@export var external_representation := false:
	set(value):
		if value == external_representation:
			return
		external_representation = value
		_apply_representation()
		representation_changed.emit(value)

## When grabbing something by its surface (without a [GXDKGrabPoint]), the palm's centre at this
## distance from the surface (m): GXDK leaves it a few millimetres inside and the palm and
## fingers looked sunk into the object. Negative = as GXDK leaves it.
@export var palm_clearance := 0.015

## With controllers, the GXDK hand's fingers are set by [GXDKControllerFingersModifier3D]
## (trigger and thumb touch, and every finger wrapping what is held) instead of just the trigger
## and the grip.
@export var controller_fingers := true

## Poses of those controller fingers for the GXDK hand (empty = the kit's). While an avatar shows
## its model, the model's profile rules instead ([member model_profile]).
@export var finger_profile: GXDKHandProfile:
	set(value):
		finger_profile = value
		_apply_finger_profile()
#endregion


#region Public variables
## If true, a piece wraps this hand: its mesh is hidden (GXDK's or, with an avatar, the avatar
## shrinks it inside the piece). Collision and grabbing do not change.
var hand_covered := false:
	set(value):
		if value == hand_covered:
			return
		hand_covered = value
		_apply_mesh()

## The avatar's forearm guide while a rigid piece carries it: returns a [Transform3D] in the
## world (origin at the wrist, +Z towards the elbow along the forearm) or null to leave it free.
## [code]Callable()[/code] = no guide.
var forearm_guide := Callable()

## Thickness of the avatar's forearm relative to its own (1 = untouched) while a piece wraps it
## (a sleeve): [GXDKArmsModifier3D] narrows it around its axis so the skin does not go through
## the piece. The piece sets it; it changes neither the length nor the collision.
var forearm_thickness := 1.0

## The hand profile of the model that draws this hand ([GXDKPlayerAvatar] sets it; null when
## the GXDK hand shows again): its poses rule the controller fingers over
## [member finger_profile].
var model_profile: GXDKHandProfile:
	set(value):
		model_profile = value
		_apply_finger_profile()

## Size of the hand the avatar draws against its model ([GXDKPlayerAvatar] sets it from
## [member GXDKPlayerAvatar.body_hand_scale] or [member GXDKPlayerAvatar.arms_hand_scale]; 1
## with the GXDK hand). The distances from the palm's centre to a surface grow with it
## ([member palm_clearance], the [code]clearance[/code] of [method get_palm_pose_on], so of
## [GXDKShapeGrabPoint]s and handles): a bigger palm is thicker and must not sink.
var palm_scale := 1.0

## Forearm with collision of this hand; assigned by itself ([GXDKForearmCollision]).
var forearm: GXDKForearmCollision
#endregion


#region Private variables
# Another model draws the hand (preview_external()).
var _preview_hidden := false
var _frame_cache := Transform3D()
var _frame_of: Skeleton3D
# Avatar shapes: [0] the palm (box), the rest the phalanges (capsules), and the transform each
# was last given.
var _avatar_shapes: Array[CollisionShape3D] = []
var _avatar_shape_transforms: Array[Transform3D] = []
#endregion


#region Public functions
## Controller fingers modifier of the GXDK hand's skeleton (null if there is none).
func get_controller_fingers_modifier() -> GXDKControllerFingersModifier3D:
	if _ghost_skeleton == null:
		return null
	return _ghost_skeleton.get_node_or_null("GXDKControllerFingersModifier3D") \
		as GXDKControllerFingersModifier3D


## true if this hand's [XRHandTracker] brings the hand the Meta Quest derives from the
## controller (hand_tracking_controller_data_source): a fixed pose around the controller that
## does not notice button touches, with the palm elsewhere and turned relative to GXDK's
## controller mode. That hand is ignored and the controllers are used, as on the PC: so the snap
## ([GXDKShapeGrabPoint], [method get_palm_pose_on]), the avatar's hand and the controller
## fingers ([GXDKControllerFingersModifier3D]) count on the same palm.
func is_controller_hand() -> bool:
	return _hand_tracker != null and _hand_tracker.has_tracking_data \
		and _hand_tracker.hand_tracking_source == XRHandTracker.HAND_TRACKING_SOURCE_CONTROLLER


func get_is_hand_tracking() -> bool:
	return super() and not is_controller_hand()


func get_hand_tracker() -> XRHandTracker:
	return null if is_controller_hand() else super()


func get_pose() -> XRPose:
	if is_controller_hand() and _controller_tracker:
		for action in fallback_pose_actions:
			var pose := _controller_tracker.get_pose(action)
			if pose:
				return pose
	return super()


## Controller pose with the forearm offset: if the forearm collided, the hand stays where the
## forearm lets it reach. GXDK uses it as the target every physics step.
func get_tracked_transform(as_global: bool = true) -> Transform3D:
	var t := _followed_transform(as_global)
	if forearm == null or t == Transform3D() or _target_override != null:
		return t
	var offset := forearm.get_offset()
	if offset == Vector3.ZERO:
		return t
	if not as_global:
		var parent := get_parent() as Node3D
		if parent:
			offset = parent.global_basis.inverse() * offset
	t.origin += offset
	return t


## Controller pose without the forearm offset (the one the forearm follows).
func get_raw_tracked_transform(as_global: bool = true) -> Transform3D:
	return _followed_transform(as_global)


## true while something else (a GXDK grab) places the hand instead of the controller.
func has_external_target() -> bool:
	return _target_override != null


## true if the hand holds something ([GXDKPickup]) or is attached to a handle
## ([method attach_palm_to]).
func is_holding() -> bool:
	return (_pickup != null and _pickup.has_picked_up()) or _target_override != null


## Anatomical frame of the GXDK hand's palm in this hand's space (origin at the palm's centre, Y
## towards the fingers, X towards the index). It includes the palm offset of
## [GXDKHandModifier3D]'s mode without hand tracking.
func get_palm_frame() -> Transform3D:
	if _hand_skeleton and _frame_of != _hand_skeleton:
		_frame_of = _hand_skeleton
		_frame_cache = GXDKAvatarCollisionHand.palm_frame_from_skeleton(_hand_skeleton, self, hand)
	return _frame_cache


## Anatomical frame of the palm taken from the [XRHandTracker] joints, in this hand's space;
## null without tracking data. With tracking the GXDK hand follows the hand tracker's pose and
## not the controller's palm, and its axes do not match the rest ones (on the Meta Quest, 90° of
## wrist turn, opposite on each side): that is why the avatar must use this frame when it
## exists.
func get_live_palm_frame() -> Variant:
	var tracker := get_hand_tracker()
	var origin := get_parent() as Node3D
	if tracker == null or origin == null:
		return null
	for j in _PALM_JOINTS:
		if not (tracker.get_hand_joint_flags(j) & XRHandTracker.HAND_JOINT_FLAG_POSITION_VALID):
			return null
	var to_local := global_transform.affine_inverse() * origin.global_transform
	return GXDKAvatarCollisionHand.palm_frame(
		to_local * tracker.get_hand_joint_transform(_PALM_JOINTS[0]).origin,
		to_local * tracker.get_hand_joint_transform(_PALM_JOINTS[1]).origin,
		to_local * tracker.get_hand_joint_transform(_PALM_JOINTS[2]).origin,
		to_local * tracker.get_hand_joint_transform(_PALM_JOINTS[3]).origin)


## Skeleton of the GXDK hand: it carries the finger pose GXDK computes (hand tracking or trigger
## and grip, plus the grabbed object's finger poses). It is hidden while the avatar draws, but
## it keeps updating. Null until GXDK creates the hand.
func get_hand_skeleton() -> Skeleton3D:
	return _hand_skeleton


## Puts the palm on a handle or knob until [code]detach_palm(anchor)[/code]: the hand follows
## [param anchor] (which may move with the piece). Global: the handle's [param center],
## [param normal] out of its surface (the palm faces the other way), the bar's [param axis] (the
## index runs along it; zero on a knob: the hand keeps the turn it had) and [param clearance]
## from the handle's centre to the palm's centre.
func attach_palm_to(anchor: Node3D, center: Vector3, normal: Vector3, axis := Vector3.ZERO,
		clearance := 0.03, priority := 1) -> void:
	var palm := get_palm_pose_on(center, normal, axis, clearance)
	if palm == Transform3D():
		return
	add_target_override(anchor, priority, anchor.global_transform.affine_inverse() * palm)


## Stops fitting the hand to [param anchor]: it follows the controller again.
func detach_palm(anchor: Node3D) -> void:
	remove_target_override(anchor)


## Fits the hand grabbing with [param pickup] to the [GXDKGrabPoint] it took, with the palm
## towards the face of [param body] closest to the point (see [method nearest_face_normal]).
## For bodies with their own grab ([code]_xr_custom_pickup_handler[/code]) whose point has no
## per-hand turn: GXDK would put both hands with the same turn and one would end with its back
## towards the piece.
static func attach_pickup_palm(pickup: GXDKPickup, body: CollisionObject3D,
		clearance := 0.0) -> void:
	var avatar_hand := pickup.get_xr_collision_hand() as GXDKAvatarCollisionHand
	var point := pickup.get_picked_up_grab_point()
	if avatar_hand == null or point == null:
		return
	var n := nearest_face_normal(body, point.global_position)
	if n != Vector3.ZERO:
		avatar_hand.attach_palm_to(body, point.global_position, n, Vector3.ZERO, clearance)


## Normal (global) of the face of [param body]'s collision shapes (their bounding boxes) closest
## to [param point]; zero if it has no shapes.
static func nearest_face_normal(body: CollisionObject3D, point: Vector3) -> Vector3:
	var box := AABB()
	var found := false
	for cs in body.find_children("*", "CollisionShape3D", true, false):
		var shape := (cs as CollisionShape3D).shape
		if shape == null or (cs as CollisionShape3D).disabled:
			continue
		var t := body.global_transform.affine_inverse() * (cs as Node3D).global_transform
		var b := t * shape.get_debug_mesh().get_aabb()
		box = b if not found else box.merge(b)
		found = true
	if not found:
		return Vector3.ZERO
	var q := body.to_local(point)
	var outside := q - q.clamp(box.position, box.end)
	var n := Vector3.ZERO
	if outside.length_squared() > 1e-10:
		n = outside.normalized()
	else:
		var lo := q - box.position
		var hi := box.end - q
		var best := INF
		for e in 3:
			if lo[e] < best:
				best = lo[e]
				n = Vector3.ZERO
				n[e] = -1.0
			if hi[e] < best:
				best = hi[e]
				n = Vector3.ZERO
				n[e] = 1.0
	return (body.global_basis * n).normalized()


## Global pose of this hand (not of the palm frame) with the palm on a handle; see
## [method attach_palm_to]. [code]Transform3D()[/code] if there is no GXDK hand yet.
## [param clearance] is multiplied by [member palm_scale].
func get_palm_pose_on(center: Vector3, normal: Vector3, axis := Vector3.ZERO,
		clearance := 0.03) -> Transform3D:
	var frame := get_palm_frame()
	if frame.basis == Basis() or normal.length_squared() < 1e-8:
		return Transform3D()
	var n := normal.normalized()
	# The index, along the bar or as the hand came, in the surface's plane.
	var current := (global_transform * frame).basis.x
	var x := axis if axis != Vector3.ZERO else current
	x -= n * x.dot(n)
	if x.length_squared() < 1e-6:
		x = Vector3.UP - n * n.y
	x = x.normalized()
	if x.dot(current) < 0.0:
		x = -x
	# Palm frame: the right palm faces X × Y, the left one the other way.
	var z := -n if hand == 1 else n
	var palm := Transform3D(Basis(x, z.cross(x), z), center + n * clearance * palm_scale)
	return palm * frame.affine_inverse()


## Trigger (x) and grip (y) of the controller, from 0 to 1.
func get_finger_curl() -> Vector2:
	var g: Variant = get_input(trigger_action)
	var r: Variant = get_input(grip_action)
	return Vector2(g if g is float else 0.0, r if r is float else 0.0)


## Palm frame of a GXDK humanoid hand scene ([code]LeftHandHumanoid.gltf[/code]...) placed at the
## origin. For hands that are not [GXDKAvatarCollisionHand].
static func palm_frame_from_scene(scene: PackedScene, side: int) -> Transform3D:
	var root := scene.instantiate() as Node3D
	var skel := _find_skeleton(root)
	var frame := palm_frame_from_skeleton(skel, root, side) if skel else Transform3D()
	root.free()
	return frame


## Palm frame of a GXDK hand skeleton, expressed in the space of [param relative_to] (an ancestor
## of the skeleton). They do not need to be in the tree.
static func palm_frame_from_skeleton(skel: Skeleton3D, relative_to: Node,
		side: int) -> Transform3D:
	var prefix := "Left" if side == 0 else "Right"
	var to_root := Transform3D()
	var n: Node = skel
	while n and n != relative_to:
		if n is Node3D:
			to_root = (n as Node3D).transform * to_root
		n = n.get_parent()
	# Same palm offset as GXDKHandModifier3D._update_on_fallback.
	var palm_offset := Vector3(-0.015 if side == 0 else 0.015, 0.0, 0.04)
	var pos := func(bone_name: String) -> Vector3:
		var i := skel.find_bone(prefix + bone_name)
		if i < 0:
			return Vector3.ZERO
		return to_root * (skel.get_bone_global_rest(i).origin + palm_offset)
	return palm_frame(pos.call("Hand"), pos.call("MiddleProximal"), pos.call("IndexProximal"),
		pos.call("LittleProximal"))


## Anatomical frame common to any hand: origin at the palm's centre, Y towards the fingers, X
## towards the index side. Used to match two different hand skeletons.
static func palm_frame(wrist: Vector3, middle: Vector3, index: Vector3,
		little: Vector3) -> Transform3D:
	var y := (middle - wrist).normalized()
	var x := index - little
	x = (x - y * x.dot(y)).normalized()
	var z := x.cross(y).normalized()
	return Transform3D(Basis(x, y, z), (wrist + middle) * 0.5)


## A hand's collision shapes from the wrist, the bases of the middle, index and little fingers
## and [param fingers] (per finger, its joints and tip): [code]palm[/code] (as
## [method palm_frame]), [code]palm_size[/code] and [code]phalanges[/code]
## ([code][a, b, radius, finger, phalanx][/code], indices in [param fingers]): what
## [GXDKArmsModifier3D] gives [method set_avatar_shapes].
static func shapes_from_points(wrist: Vector3, middle: Vector3, index: Vector3, little: Vector3,
		fingers: Array, thickness: float, min_radius: float, min_palm: float) -> Dictionary:
	var width := index.distance_to(little)
	var r := maxf(thickness * width / 3.0, min_radius)
	var phalanges := []
	for f in fingers.size():
		var p: Array = fingers[f]
		for k in p.size() - 1:
			phalanges.append([p[k], p[k + 1], r, f, k])
	return {
		"palm": GXDKAvatarCollisionHand.palm_frame(wrist, middle, index, little),
		"palm_size": Vector3(width + 2.0 * r, wrist.distance_to(middle), maxf(3.0 * r, min_palm)),
		"phalanges": phalanges,
	}


## Per finger chain of [param skel] ([param chains]: its bones, from the base), its joints and its
## tip ([param tip_local]: from the last phalanx, in its space), through [param xform]: the
## [code]fingers[/code] of [method shapes_from_points].
static func finger_points(skel: Skeleton3D, chains: Array, tip_local: Array,
		xform: Transform3D) -> Array:
	var out := []
	for c in chains.size():
		var chain: PackedInt32Array = chains[c]
		var p: Array[Vector3] = []
		for i in chain:
			p.append(xform * skel.get_bone_global_pose(i).origin)
		# The tip turns with the last phalanx (it does not follow the previous one's direction).
		var last := skel.get_bone_global_pose(chain[chain.size() - 1])
		p.append(xform * (last.origin + last.basis * (tip_local[c] as Vector3)))
		out.append(p)
	return out


## The [code]phalanges[/code] of [method shapes_from_points] with radius [param r], from the same
## points as [method finger_points], written into [param out] without building them: its
## entries are reused (and added or removed to fit), so it can be the same array every frame.
static func phalanges_into(skel: Skeleton3D, chains: Array, tip_local: Array,
		xform: Transform3D, r: float, out: Array) -> void:
	var i := 0
	for c in chains.size():
		var chain: PackedInt32Array = chains[c]
		var n := chain.size()
		var a := xform * skel.get_bone_global_pose(chain[0]).origin
		for k in n:
			var b: Vector3
			if k + 1 < n:
				b = xform * skel.get_bone_global_pose(chain[k + 1]).origin
			else:
				var last := skel.get_bone_global_pose(chain[k])
				b = xform * (last.origin + last.basis * (tip_local[c] as Vector3))
			if i < out.size():
				var ph: Array = out[i]
				ph[0] = a
				ph[1] = b
				ph[2] = r
				ph[3] = c
				ph[4] = k
			else:
				out.append([a, b, r, c, k])
			a = b
			i += 1
	out.resize(i)


## Hides the GXDK hand mesh and ghost hand when another model draws the hand, without touching
## [code]show_hand_mesh[/code] or [member external_representation], so a scene saves nothing
## different (for editor tools). The hand remembers it until it is called with false.
## [GXDKPlayerAvatar] does not need it: it hides the hands it draws, in the editor and in game,
## with [method GXDKCollisionHand.set_visuals_hidden_by].
func preview_external(hide_mesh: bool) -> void:
	_preview_hidden = hide_mesh
	_apply_mesh()


## true while [method preview_external] hides the GXDK hand mesh.
func is_preview_external() -> bool:
	return _preview_hidden


## The avatar's palm and phalanges as this hand's collision shapes, in its space: [param palm] is
## the box (centre and axes) of size [param palm_size]; [param phalanges], a list of
## [code][a: Vector3, b: Vector3, radius: float][/code]. Only with
## [member external_representation].
func set_avatar_shapes(palm: Transform3D, palm_size: Vector3, phalanges: Array) -> void:
	if not external_representation or Engine.is_editor_hint():
		return
	_set_gxdk_shapes_enabled(false)
	while _avatar_shapes.size() < phalanges.size() + 1:
		var cs := CollisionShape3D.new()
		cs.name = "AvatarPalm" if _avatar_shapes.is_empty() \
			else "AvatarPhalanx%d" % _avatar_shapes.size()
		cs.shape = BoxShape3D.new() if _avatar_shapes.is_empty() else CapsuleShape3D.new()
		cs.debug_color = debug_color
		add_child(cs, false, Node.INTERNAL_MODE_BACK)
		_avatar_shapes.append(cs)
		_avatar_shape_transforms.append(cs.transform)
	# `disabled` and the size are only touched if they change: each change rebuilds the body's
	# shape in the physics server and, if it happens every frame, a fast hand goes through meshes.
	for i in _avatar_shapes.size():
		var off := i > phalanges.size()
		if _avatar_shapes[i].disabled != off:
			_avatar_shapes[i].disabled = off
	var box := _avatar_shapes[0].shape as BoxShape3D
	var dif := (box.size - palm_size).abs()
	if maxf(dif.x, maxf(dif.y, dif.z)) > 1e-3:
		box.size = palm_size
	# Like the sizes, the transforms only when they change (SHAPE_MOVE_THRESHOLD).
	_place_shape(0, palm)
	for i in phalanges.size():
		var a: Vector3 = phalanges[i][0]
		var b: Vector3 = phalanges[i][1]
		var r: float = phalanges[i][2]
		var axis := b - a
		var length := axis.length()
		if length < 1e-4:
			if not _avatar_shapes[i + 1].disabled:
				_avatar_shapes[i + 1].disabled = true
			continue
		var capsule := _avatar_shapes[i + 1].shape as CapsuleShape3D
		# The resource is only changed if it really varies (changing it rebuilds the shape).
		if absf(capsule.radius - r) > 5e-4:
			capsule.radius = r
		if absf(capsule.height - (length + 2.0 * r)) > 1e-3:
			capsule.height = length + 2.0 * r
		var y := axis / length
		var x := y.cross(Vector3.UP if absf(y.y) < 0.9 else Vector3.RIGHT).normalized()
		# _place_shape() inline: per phalanx a call costs more than the check.
		var t := Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5)
		var was := _avatar_shape_transforms[i + 1]
		if was.origin.distance_squared_to(t.origin) > _SHAPE_MOVE_SQUARED \
				or (was.basis.x - t.basis.x).length_squared() + (was.basis.y - t.basis.y) \
				.length_squared() + (was.basis.z - t.basis.z).length_squared() > _SHAPE_TURN_CHORD:
			_avatar_shape_transforms[i + 1] = t
			_avatar_shapes[i + 1].transform = t


## Removes the avatar shapes and the GXDK phalanges come back.
func clear_avatar_shapes() -> void:
	for cs in _avatar_shapes:
		cs.queue_free()
	_avatar_shapes.clear()
	_avatar_shape_transforms.clear()
	_set_gxdk_shapes_enabled(true)
#endregion


#region Private functions
func _ready() -> void:
	super()
	if not Engine.is_editor_hint():
		if _pickup:
			_pickup.picked_up.connect(_on_picked_up)
		hand_mesh_changed.connect(_add_controller_fingers)
		_add_controller_fingers()


# With controllers, the GXDK hand's fingers are placed by GXDKControllerFingersModifier3D,
# after GXDK's modifiers on its ghost skeleton (the one copied to the hand and the
# avatar).
func _add_controller_fingers() -> void:
	if not controller_fingers or _ghost_skeleton == null \
			or get_controller_fingers_modifier() != null:
		return
	var mod := GXDKControllerFingersModifier3D.new()
	mod.name = "GXDKControllerFingersModifier3D"
	mod.hand = self
	if _finger_profile_in_use():
		mod.use_profile(_finger_profile_in_use())
	_ghost_skeleton.add_child(mod)


# The controller fingers take the poses of the profile in use (the kit's without one).
func _apply_finger_profile() -> void:
	var mod := get_controller_fingers_modifier()
	if mod:
		mod.use_profile(_finger_profile_in_use())


# The model's profile or, without one, finger_profile (null = the kit's poses).
func _finger_profile_in_use() -> GXDKHandProfile:
	return model_profile if model_profile else finger_profile


# Surface grab: GXDK puts the palm at the contact point of its detection, a few millimetres
# inside the object. It is moved along the palm up to `palm_clearance` from the surface (a ray
# only against the object). Bodies with their own grab place the hand themselves.
func _on_picked_up(by: GXDKPickup, what: PhysicsBody3D) -> void:
	if palm_clearance < 0.0 or by.get_picked_up_grab_point() != null \
			or _target_override != what or what.has_method("_xr_custom_pickup_handler"):
		return
	var frame := get_palm_frame()
	if frame.basis == Basis():
		return
	var target := what.global_transform * _target_offset
	var palm := target * frame
	var n := (palm.basis.z * (1.0 if hand == 1 else -1.0)).normalized()
	var ray := PhysicsRayQueryParameters3D.create(palm.origin - n * 0.06, palm.origin + n * 0.1,
		what.collision_layer)
	var excluded: Array[RID] = [get_rid()]
	var r := PhysicsIntersectRayResult3D.new()
	for i in 4:
		ray.exclude = excluded
		if not get_world_3d().direct_space_state.intersect_ray_into(ray, r):
			return
		if r.collider == what:
			var shift := n * n.dot(r.position - n * palm_clearance * palm_scale - palm.origin)
			target.origin += shift
			add_target_override(what, 1, what.global_transform.affine_inverse() * target)
			return
		excluded.append(r.collider_rid)


# GXDK's, except with the controller hand: then the controller's with GXDK's offset
# (fallback_offset_*), as if there were no XRHandTracker.
func _followed_transform(as_global: bool) -> Transform3D:
	if is_controller_hand() and _controller_tracker:
		var parent := get_parent() as Node3D
		var to_global := parent.global_transform if as_global and parent else Transform3D()
		var offset := Transform3D(Basis.from_euler(fallback_offset_rotation),
			fallback_offset_position)
		for action in fallback_pose_actions:
			var pose := _controller_tracker.get_pose(action)
			if pose and pose.has_tracking_data:
				return to_global * pose.get_adjusted_transform() * offset
	return super.get_tracked_transform(as_global)


# GXDK phalanges (the palm is not turned off). GXDK creates them when updating its skeleton:
# they are all checked every time.
func _set_gxdk_shapes_enabled(enabled: bool) -> void:
	for key: Variant in _digit_collision_shapes:
		var cs := _digit_collision_shapes[key] as CollisionShape3D
		if cs and cs.disabled == enabled:
			cs.disabled = not enabled


# Puts avatar shape [param i] at [param t] if that moves it more than SHAPE_MOVE_THRESHOLD or
# turns it more than SHAPE_TURN_THRESHOLD from where it was last put (both bases orthonormal).
func _place_shape(i: int, t: Transform3D) -> void:
	var was := _avatar_shape_transforms[i]
	if was.origin.distance_squared_to(t.origin) <= _SHAPE_MOVE_SQUARED \
			and (was.basis.x - t.basis.x).length_squared() + (was.basis.y - t.basis.y) \
			.length_squared() + (was.basis.z - t.basis.z).length_squared() <= _SHAPE_TURN_CHORD:
		return
	_avatar_shape_transforms[i] = t
	_avatar_shapes[i].transform = t


func _apply_representation() -> void:
	_apply_mesh()
	if not external_representation:
		clear_avatar_shapes()


# GXDK's mesh and ghost hand are hidden while another model draws them or the hand is covered
# (P36: show_hand_mesh and enable_ghost_hand are not written).
func _apply_mesh() -> void:
	set_visuals_hidden_by(self, external_representation or hand_covered or _preview_hidden)


static func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var s := _find_skeleton(c)
		if s:
			return s
	return null
#endregion
