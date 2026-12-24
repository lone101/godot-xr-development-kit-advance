#-------------------------------------------------------------------------------
# test_hand_scale.gd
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

extends Node3D

## Headless test of the hand scale of the avatar (fork issue #70):
## [member GXDKPlayerAvatar.body_hand_scale] in [code]FULL_BODY[/code] and
## [member GXDKPlayerAvatar.arms_hand_scale] in [code]IK_ARMS[/code].[br]
## For each mode and each scale (1, 1.4 and 0.7), with the right controller held still and the
## wrist bent, on the pose after the modifiers it checks that:[br]
## - the hand bone has the scale asked for against its rest, the same on its three axes;[br]
## - neither the hand nor any finger bone is sheared (largest |cos| between two axes);[br]
## - the avatar's palm stays on the GXDK hand's palm, within 1 mm (the wrist moves, the palm does
##   not; up to RC13 a scaled model put it 1 to 10 mm off);[br]
## - the fingertip ([GXDKFingertipTouch]) is on the avatar's index tip, and its distance to the
##   palm, the palm's length and the phalanges' radius given to the physical hand scale with it;[br]
## - grabbing a box with a [GXDKShapeGrabPoint] from the front, it is held, the palm's centre ends
##   up [member GXDKShapeGrabPoint.clearance] times the scale away from the face
##   ([member GXDKAvatarCollisionHand.palm_scale]), with the avatar's palm on it, and the box
##   follows the hand.[br]
## Usage: [code]res://tests/test_hand_scale.tscn[/code].

const Bench := preload("res://tests/gxdk_test_bench.gd")
const SCALES := [1.0, 1.4, 0.7]
## Largest shear allowed in the hand or a finger (|cos| between two axes, about 0.3°).
const MAX_SHEAR := 0.005
## Largest error of the hand bone's scale against the one asked for.
const MAX_SCALE_ERROR := 0.01
## Largest error of a length that has to scale with the hand (fraction).
const MAX_RATIO_ERROR := 0.03
## How far the avatar's palm may move from where it was with scale 1 (m).
const MAX_PALM_SHIFT := 0.003
## How far the avatar's palm may be from the GXDK hand's (m): the hand bone's offset is in metres.
const MAX_PALM_GAP := 0.001
## How far the fingertip may be from the avatar's index tip (m).
const MAX_TIP_GAP := 0.001
## The arms modifier's default [member GXDKArmsModifier3D.min_finger_radius] (m).
const MIN_FINGER_RADIUS := 0.006
## Box on the table: centre of its base and size.
const BOX_AT := Vector3(0.2, 0.75, -0.45)
const BOX_SIZE := Vector3(0.08, 0.2, 0.08)
## Largest error of the palm's distance to the face against clearance × scale (m).
const MAX_CLEARANCE_ERROR := 0.004
## The least the box has to move when the hand rises 20 cm.
const MIN_FOLLOW := 0.15
const IDLE := Vector3(0.22, 1.05, -0.3)

var _failures: Array[String] = []
var _origin: XROrigin3D
var _camera: XRCamera3D
var _tracker: XRControllerTracker
var _hand: GXDKAvatarCollisionHand
var _avatar: GXDKPlayerAvatar
var _tip: GXDKFingertipTouch
var _player: Node3D


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.35, 0.35, 0.38))
	Bench.add_box(self, BOX_AT - Vector3(0, 0.375, 0), Vector3(0.8, 0.75, 0.5),
		Color(0.55, 0.42, 0.3))
	Bench.desktop_camera(self)
	_tracker = Bench.add_controller_tracker(1)
	for mode in [2, 1]:
		await _test_mode(mode)
	Bench.finish(get_tree(), "hand_scale", _failures)


func _test_mode(mode: int) -> void:
	var label: String = Bench.MODE_NAMES[mode]
	_player = Bench.make_player(mode)
	_hand = _player.get_node("XROrigin3D/RightCollisionHand") as GXDKAvatarCollisionHand
	var pickup := GXDKPickup.new()
	pickup.name = "GXDKPickup"
	pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK
	_hand.add_child(pickup)
	_tip = GXDKFingertipTouch.new()
	_hand.add_child(_tip)
	add_child(_player)
	_origin = _player.get_node("XROrigin3D")
	_camera = _player.get_node("XROrigin3D/XRCamera3D")
	_avatar = _player.get_node("XROrigin3D/GXDKPlayerAvatar")
	await _hold(40, _idle_pose(), 0.0)
	if _avatar.get_skeleton() == null or _avatar.get_active_mode() != mode:
		_failures.append("%s: the avatar has no model" % label)
		await _free_player()
		return
	var base := {}
	for k: float in SCALES:
		_set_scale(mode, k)
		await _hold(15, _idle_pose(), 0.0)
		var m: Dictionary = await _measure()
		if m.is_empty():
			_failures.append("%s x%.1f: the skeleton was not updated" % [label, k])
			continue
		if k == 1.0:
			base = m
		_check(label, k, m, base)
		if k != 0.7:
			await _grab(label, k)
	_set_scale(mode, 1.0)
	await _free_player()


func _set_scale(mode: int, k: float) -> void:
	if mode == 2:
		_avatar.body_hand_scale = k
	else:
		_avatar.arms_hand_scale = k


## On the pose after the modifiers: the hand bone's scale against rest, the shear of the hand and
## of its fingers, both palms, the fingertip (the node and the avatar's) and the shapes of the
## physical hand.
func _measure() -> Dictionary:
	var skel := _avatar.get_skeleton()
	var bones := _avatar.get_bones()
	var hand_bone: int = bones["hand_r"]
	var out := {}
	var grab := func() -> void:
		if not out.is_empty():
			return
		var pose := skel.get_bone_global_pose(hand_bone)
		var rest := skel.get_bone_global_rest(hand_bone)
		out["scale"] = pose.basis.get_scale() / rest.basis.get_scale()
		out["hand_shear"] = shear(pose.basis)
		var worst := 0.0
		for b in skel.get_bone_count():
			if b != hand_bone and _descends_from(skel, b, hand_bone):
				worst = maxf(worst, shear(skel.get_bone_global_pose(b).basis))
		out["finger_shear"] = worst
		out["avatar_palm"] = _avatar.get_hand_frame(1)
		out["palm"] = Bench.palm(_hand)
		out["tip"] = _avatar.get_fingertip(1, 1)
	skel.skeleton_updated.connect(grab)
	await get_tree().process_frame
	await get_tree().process_frame
	skel.skeleton_updated.disconnect(grab)
	if out.is_empty() or not out["avatar_palm"] is Transform3D or not out["tip"] is Transform3D:
		return {}
	out["tip_node"] = _tip.global_position
	var radius := 0.0
	for c in _hand.get_children(true):
		var cs := c as CollisionShape3D
		if cs == null or cs.disabled:
			continue
		if cs.name == &"AvatarPalm":
			out["palm_length"] = (cs.shape as BoxShape3D).size.y
		elif cs.name.begins_with("AvatarPhalanx"):
			radius = maxf(radius, (cs.shape as CapsuleShape3D).radius)
	out["radius"] = radius
	return out


func _check(label: String, k: float, m: Dictionary, base: Dictionary) -> void:
	var tag := "%s x%.1f" % [label, k]
	var sc: Vector3 = m["scale"]
	var avatar_palm: Transform3D = m["avatar_palm"]
	var palm: Transform3D = m["palm"]
	var tip: Transform3D = m["tip"]
	var reach := tip.origin.distance_to(avatar_palm.origin)
	var base_palm: Vector3 = (base["avatar_palm"] as Transform3D).origin \
		- (base["palm"] as Transform3D).origin
	var shift := (avatar_palm.origin - palm.origin).distance_to(base_palm)
	var tip_gap := (m["tip_node"] as Vector3).distance_to(tip.origin)
	var ratios := Vector3(reach / (base["tip"] as Transform3D).origin.distance_to(
		(base["avatar_palm"] as Transform3D).origin),
		m.get("palm_length", 0.0) / maxf(base.get("palm_length", 1.0), 1e-6),
		m["radius"] / maxf(base["radius"], 1e-6))
	print(("%s: hand bone scale %s, shear hand %.4f fingers %.4f, avatar palm %.4f m from the "
		+ "GXDK palm (shift %.4f), tip gap %.4f, palm→tip x%.3f, palm length x%.3f, phalanx "
		+ "radius x%.3f") % [tag, sc, m["hand_shear"], m["finger_shear"],
		avatar_palm.origin.distance_to(palm.origin), shift, tip_gap, ratios.x, ratios.y,
		ratios.z])
	if maxf(absf(sc.x - k), maxf(absf(sc.y - k), absf(sc.z - k))) > MAX_SCALE_ERROR:
		_failures.append("%s: hand bone scale %s" % [tag, sc])
	if m["hand_shear"] > MAX_SHEAR or m["finger_shear"] > MAX_SHEAR:
		_failures.append("%s: sheared (hand %.4f, fingers %.4f)" % [tag, m["hand_shear"],
			m["finger_shear"]])
	if shift > MAX_PALM_SHIFT:
		_failures.append("%s: the avatar's palm moves %.4f m off the GXDK palm" % [tag, shift])
	var gap := avatar_palm.origin.distance_to(palm.origin)
	if gap > MAX_PALM_GAP:
		_failures.append("%s: the avatar's palm is %.4f m from the GXDK palm" % [tag, gap])
	if tip_gap > MAX_TIP_GAP:
		_failures.append("%s: the fingertip is %.4f m from the index tip" % [tag, tip_gap])
	# The phalanges never go below the physical hand's minimum radius (GXDKArmsModifier3D).
	var expected := Vector3(k, k, maxf(k, MIN_FINGER_RADIUS / maxf(base["radius"], 1e-6)))
	for i in 3:
		if absf(ratios[i] - expected[i]) > MAX_RATIO_ERROR * expected[i]:
			_failures.append("%s: %s scales x%.3f" % [tag,
				["palm→tip", "the palm's length", "the phalanges' radius"][i], ratios[i]])


## Grabs a box from the front with a GXDKShapeGrabPoint and lifts it.
func _grab(label: String, k: float) -> void:
	var tag := "%s x%.1f grab" % [label, k]
	var obj := _make_box()
	add_child(obj)
	obj.global_position = BOX_AT
	await _hold(20, _idle_pose(), 0.0)
	var shape := obj.get_node("Shape") as CollisionShape3D
	var center := shape.global_position
	var pose := Transform3D(Bench.palm_toward(Vector3.FORWARD, Vector3.UP),
		center + Vector3(0, 0, BOX_SIZE.z * 0.5 + 0.045))
	var far := Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.15))
	await _hold(20, far, 0.0)
	for i in 20:
		await _hold(1, far.interpolate_with(pose, (i + 1) / 20.0), 0.0)
	await _hold(10, pose, 0.0)
	await _hold(25, pose, 1.0)
	var held := GXDKPickup.picked_up_by(obj) != null
	var m: Dictionary = await _measure()
	var clearance := (obj.get_node("GrabPoint") as GXDKShapeGrabPoint).clearance
	var gap := INF
	var palms := INF
	if not m.is_empty():
		var local := shape.global_transform.affine_inverse() * (m["palm"] as Transform3D).origin
		gap = local.z - BOX_SIZE.z * 0.5
		palms = (m["avatar_palm"] as Transform3D).origin.distance_to(
			(m["palm"] as Transform3D).origin)
	var p0 := obj.global_position
	await _hold(30, Transform3D(pose.basis, pose.origin + Vector3(0, 0.2, 0.05)), 1.0)
	var moved := obj.global_position.distance_to(p0)
	print("%s: held=%s, palm %.4f m from the face (clearance x scale %.4f), avatar palm %.4f m "
		% [tag, held, gap, clearance * k, palms] + "from the GXDK palm, box moved %.3f m" % moved)
	if not held:
		_failures.append("%s: not grabbed" % tag)
	elif absf(gap - clearance * k) > MAX_CLEARANCE_ERROR:
		_failures.append("%s: the palm is %.4f m from the face (expected %.4f)" % [tag, gap,
			clearance * k])
	if held and moved < MIN_FOLLOW:
		_failures.append("%s: the box does not follow the hand (%.3f m)" % [tag, moved])
	await _hold(20, _idle_pose(), 0.0)
	await _free_object(obj)


func _make_box() -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = "Box"
	body.collision_layer = 3
	body.collision_mask = 3
	body.mass = 0.4
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var box := BoxShape3D.new()
	box.size = BOX_SIZE
	cs.shape = box
	cs.position.y = BOX_SIZE.y * 0.5
	body.add_child(cs)
	var mesh := Bench.box_mesh(BOX_SIZE, Color(0.3, 0.5, 0.8))
	mesh.position.y = BOX_SIZE.y * 0.5
	body.add_child(mesh)
	var grab := GXDKShapeGrabPoint.new()
	grab.name = "GrabPoint"
	grab.grab_shape = 0
	grab.size = BOX_SIZE
	grab.faces = 63
	grab.position.y = BOX_SIZE.y * 0.5
	body.add_child(grab)
	body.add_child(GXDKRigidBodyBehaviour.new())
	return body


## Drops and frees [param obj] once no body of the player keeps it as a collision exception (see
## test_finger_grab).
func _free_object(obj: RigidBody3D) -> void:
	var player := _origin.get_parent() as PhysicsBody3D
	var bodies: Array[Node] = [player]
	bodies.append_array(player.find_children("*", "PhysicsBody3D", true, false))
	for i in 120:
		if not bodies.any(func(b: Node) -> bool:
				return (b as PhysicsBody3D).get_collision_exceptions().has(obj)):
			break
		await _hold(1, _idle_pose(), 0.0)
	for b: Node in bodies:
		if (b as PhysicsBody3D).get_collision_exceptions().has(obj):
			(b as PhysicsBody3D).remove_collision_exception_with(obj)
	obj.queue_free()
	await get_tree().physics_frame


func _free_player() -> void:
	remove_child(_player)
	_player.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame


func _idle_pose() -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(deg_to_rad(-40.0), deg_to_rad(-35.0), 0.0)), IDLE)


## Shear of [param b]: the largest |cos| between two of its normalised axes (0 = orthogonal).
static func shear(b: Basis) -> float:
	var x := b.x.normalized()
	var y := b.y.normalized()
	var z := b.z.normalized()
	return maxf(maxf(absf(x.dot(y)), absf(y.dot(z))), absf(z.dot(x)))


func _descends_from(skel: Skeleton3D, bone: int, ancestor: int) -> bool:
	var p := skel.get_bone_parent(bone)
	while p >= 0:
		if p == ancestor:
			return true
		p = skel.get_bone_parent(p)
	return false


## The head at 1.6 m and the right controller at [param pose] (world), with [param grip], for
## [param frames] physics frames.
func _hold(frames: int, pose: Transform3D, grip: float) -> void:
	for i in frames:
		_camera.global_transform = Transform3D(Basis(), Vector3(0, 1.6, 0))
		Bench.set_grip_pose(_tracker, _origin, pose)
		_tracker.set_input(&"grip", grip)
		_tracker.set_input(&"grip_click", grip > 0.5)
		await get_tree().physics_frame
