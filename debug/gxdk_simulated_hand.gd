#-------------------------------------------------------------------------------
# gxdk_simulated_hand.gd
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

class_name GXDKSimulatedHand
extends RefCounted

## A simulated tracked hand: the joints an [XRHandTracker] gives, without a headset.
##
## [GXDKDesktopSimulator] uses it to publish hand tracking, and the test bench to drive
## [GXDKTrackedHandInput], [GXDKHandPoseSignals] and [GXDKFingertipTouch]. The joints come from the
## skeleton of the GXDK hand ([code]hands/gltf/[/code]) with its fingers bent in one of a few
## [enum Shape]s, so the GXDK hand shows the same pose with hand tracking as the skeleton: bone
## [code]i[/code] is joint [code]i + 1[/code] and the palm joint is the hand's origin. The
## [code]default[/code] pose of the tracker is the hand pose, as with controllers.[br]
## The pinch closes the thumb and index tips (about 1 mm apart at 1.0) and blends from any shape.

## The hand shapes.
enum Shape {
	OPEN, ## All fingers straight.
	FIST, ## All fingers closed, the thumb over them.
	POINT, ## The index straight, the rest closed.
	PINCH, ## The thumb and index tips together, the other fingers relaxed.
	THUMBS_UP, ## The thumb straight, the other fingers closed.
}

## Names of the shapes, for the status line.
const SHAPE_NAMES: Array[String] = ["open", "fist", "point", "pinch", "thumbs up"]
## The GXDK hands, left and right.
const HAND_SCENES: Array[String] = [
	"res://addons/godot-xr-development-kit/hands/gltf/LeftHandHumanoid.gltf",
	"res://addons/godot-xr-development-kit/hands/gltf/RightHandHumanoid.gltf",
]
## Tracker names, left and right.
const TRACKER_NAMES: Array[StringName] = [&"/user/hand_tracker/left", &"/user/hand_tracker/right"]
## Bones of the thumb (metacarpal, proximal, distal) and of each finger's proximal, intermediate
## and distal phalanges.
const THUMB := [1, 2, 3]
const FINGERS := [[6, 7, 8], [11, 12, 13], [16, 17, 18], [21, 22, 23]]
## A closed finger (proximal, intermediate, distal bends, radians).
const CLOSED := Vector3(1.3, 1.5, 1.0)
## A relaxed finger.
const RELAXED := Vector3(0.3, 0.4, 0.2)
## The thumb over the closed fingers (Euler of its metacarpal; right hand).
const THUMB_OVER := Vector3(0.2, 0.0, 0.4)
## The pinch: index bends and the thumb's metacarpal Euler, proximal and distal bends (right hand),
## found by search so that the tips meet.
const PINCH_INDEX := Vector3(0.5, 0.8, 0.48)
const PINCH_THUMB := Vector3(0.4, 0.0, 0.2)
const PINCH_THUMB_BENDS := Vector2(0.2, 0.0)

# hand -> [Array[Transform3D] bone rests, PackedInt32Array parents].
static var _skeletons: Dictionary = {}


## A new hand tracker for [param hand] (0 left, 1 right), not registered.
static func make_tracker(hand: int) -> XRHandTracker:
	var tracker := XRHandTracker.new()
	tracker.name = TRACKER_NAMES[hand]
	tracker.type = XRServer.TRACKER_HAND
	tracker.hand = XRPositionalTracker.TRACKER_HAND_LEFT if hand == 0 \
		else XRPositionalTracker.TRACKER_HAND_RIGHT
	tracker.hand_tracking_source = XRHandTracker.HAND_TRACKING_SOURCE_UNOBSTRUCTED
	return tracker


## Bone rotations (Euler, radians, in each bone's space) of [param shape] blended towards the
## pinch by [param pinch] (0..1), for [param hand]. Bone index -> [Vector3].
static func get_rotations(hand: int, shape: Shape, pinch: float = 0.0) -> Dictionary:
	var rotations := _shape_rotations(shape)
	pinch = clampf(pinch, 0.0, 1.0)
	if pinch > 0.0:
		var target := _shape_rotations(Shape.PINCH)
		for bone in target:
			rotations[bone] = (rotations.get(bone, Vector3()) as Vector3).lerp(target[bone], pinch)
	if hand == 0:
		for bone in rotations:
			var r: Vector3 = rotations[bone]
			rotations[bone] = Vector3(r.x, -r.y, -r.z)
	return rotations


## The 26 joints ([enum XRHandTracker.HandJoint] order) of [param hand] in [param shape], blended
## towards the pinch by [param pinch], in the hand's space (the palm joint is the identity).
static func get_joints(hand: int, shape: Shape, pinch: float = 0.0) -> Array[Transform3D]:
	var skeleton := _skeleton(hand)
	var rests: Array[Transform3D] = skeleton[0]
	var parents: PackedInt32Array = skeleton[1]
	var rotations := get_rotations(hand, shape, pinch)
	var globals: Array[Transform3D] = []
	for i in rests.size():
		var local := rests[i]
		if rotations.has(i):
			local = local * Transform3D(Basis.from_euler(rotations[i]), Vector3())
		globals.append(local if parents[i] < 0 else globals[parents[i]] * local)
	var joints: Array[Transform3D] = [Transform3D()]
	joints.append_array(globals)
	joints.resize(XRHandTracker.HAND_JOINT_MAX)
	return joints


## Publishes [param joints] (in the hand's space) on [param tracker] at [param pose] (in the
## tracking space), with [param velocity], and marks it tracked.
static func publish(tracker: XRHandTracker, pose: Transform3D, joints: Array[Transform3D],
		velocity: Vector3 = Vector3()) -> void:
	var flags := XRHandTracker.HAND_JOINT_FLAG_POSITION_VALID \
		| XRHandTracker.HAND_JOINT_FLAG_ORIENTATION_VALID \
		| XRHandTracker.HAND_JOINT_FLAG_POSITION_TRACKED \
		| XRHandTracker.HAND_JOINT_FLAG_ORIENTATION_TRACKED
	for j in joints.size():
		tracker.set_hand_joint_transform(j, pose * joints[j])
		tracker.set_hand_joint_flags(j, flags)
		tracker.set_hand_joint_radius(j, 0.008)
	tracker.set_pose(&"default", pose, velocity, Vector3(), XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	tracker.has_tracking_data = true


# Rotations of a shape for the right hand.
static func _shape_rotations(shape: Shape) -> Dictionary:
	var r := {}
	match shape:
		Shape.FIST, Shape.POINT, Shape.THUMBS_UP:
			for f in 4:
				if f == 0 and shape == Shape.POINT:
					continue
				_bend(r, FINGERS[f], CLOSED)
			if shape != Shape.THUMBS_UP:
				r[THUMB[0]] = THUMB_OVER
		Shape.PINCH:
			_bend(r, FINGERS[0], PINCH_INDEX)
			for f in range(1, 4):
				_bend(r, FINGERS[f], RELAXED)
			r[THUMB[0]] = PINCH_THUMB
			r[THUMB[1]] = Vector3(PINCH_THUMB_BENDS.x, 0.0, 0.0)
			r[THUMB[2]] = Vector3(PINCH_THUMB_BENDS.y, 0.0, 0.0)
	return r


static func _bend(rotations: Dictionary, bones: Array, bends: Vector3) -> void:
	for k in 3:
		rotations[bones[k]] = Vector3(bends[k], 0.0, 0.0)


static func _skeleton(hand: int) -> Array:
	if not _skeletons.has(hand):
		var rests: Array[Transform3D] = []
		var parents := PackedInt32Array()
		var root := (load(HAND_SCENES[hand]) as PackedScene).instantiate()
		var found := root.find_children("*", "Skeleton3D", true, false)
		if not found.is_empty():
			var skel := found[0] as Skeleton3D
			for i in skel.get_bone_count():
				rests.append(skel.get_bone_rest(i))
				parents.append(skel.get_bone_parent(i))
		root.free()
		_skeletons[hand] = [rests, parents]
	return _skeletons[hand]
