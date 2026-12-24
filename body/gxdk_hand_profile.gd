#-------------------------------------------------------------------------------
# gxdk_hand_profile.gd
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
class_name GXDKHandProfile
extends Resource

## GXDK Hand Profile
##
## The controller finger poses of one hand model, and how its fingers turn about their own axis.
##
## With controllers, [GXDKControllerFingersModifier3D] moves each finger of the GXDK hand from
## [member relaxed_pose] (closure 0) through [member controller_pose] (0.5) to
## [member closed_pose] (1), and to [member grab_pose] while holding something. An empty pose
## uses the kit's ([method get_default_pose]).[br]
## An avatar copies from the GXDK hand only where each phalanx points ([GXDKArmsModifier3D]),
## not how it turns about its own axis. On a model whose thumb (or a finger) rests rolled
## differently from the GXDK one, the joint then bends sideways to the way its skin was weighted
## and the finger looks broken. The [b]roll[/b] values turn each phalanx about its own axis after
## the copy (the base, middle and tip phalanx of each finger; for the thumb, its metacarpal,
## proximal and distal). They are given for the right hand; the left one is mirrored.[br]
## A thumb whose rest is far from the GXDK one turns a lot to point where the GXDK thumb points,
## and drags the skin of its base (a "hook" thumb). [member thumb_rest_relative] copies it instead
## as the same turn from its own rest that the GXDK thumb makes from its rest (twist included);
## [member fingers_rest_relative] does the same for the other fingers. The poses' thumb twist
## ([member GXDKFingerPoses.thumb_metacarpal_twist]) reaches the avatar either way.[br]
## [member thumb_up_pose], if set, lifts the thumb while the grip is pressed and the thumb is
## away from the controller (controllers with a thumb proximity sensor).[br]
## Each closure pose gives the fingers that the controller moves; in one controller state the
## fingers it does not move take the pose their own closure is at (with the index on the trigger,
## the others are at rest). [member state_poses] sets those fingers apart in one state (with the
## thumb up, the index curled): only there, blended in and out with the controller's inputs
## ([constant GXDKControllerFingersModifier3D.STATES]).[br]
## [GXDKPlayerAvatar] takes one per model ([member GXDKPlayerAvatar.arms_hand_profile],
## [member GXDKPlayerAvatar.body_hand_profile]) and passes it to the hands and the arms;
## [member GXDKAvatarCollisionHand.finger_profile] is the one of the GXDK hand.
## [member hand_skin], if set, replaces the skin weights of the model's hands with ones computed
## from its finger bones, for hands that pinch or collapse when posed. The editor's
## "GXDK Finger Poses" dock creates and edits them on the model itself.


#region Constants
## The poses of a profile: the closure ones in order, the one used while holding and the
## optional thumb up one ([member thumb_up_pose]: without it there is no thumb up).
const POSE_NAMES: Array[String] = ["relaxed", "controller", "closed", "grab", "thumb_up"]
## The kit's poses, used where a profile has none.
const DEFAULT_POSES := {
	"relaxed": "res://addons/gxdk_advance/body/poses/gxdk_fingers_relaxed.tres",
	"controller": "res://addons/gxdk_advance/body/poses/gxdk_fingers_on_controller.tres",
	"closed": "res://addons/gxdk_advance/body/poses/gxdk_fingers_closed.tres",
	"grab": "res://addons/gxdk_advance/body/poses/gxdk_fingers_grab.tres",
	"thumb_up": "res://addons/gxdk_advance/body/poses/gxdk_fingers_thumb_up.tres",
}
## Roll properties, in the order of [constant GXDKBoneProfile.FINGERS].
const ROLL_PROPERTIES: Array[String] = [
	"thumb_roll", "index_roll", "middle_roll", "ring_roll", "little_roll"]
## The controller states [member state_poses] can set fingers in, in the order of
## [constant GXDKControllerFingersModifier3D.STATES].
const STATE_NAMES: Array[String] = ["trigger_touch", "trigger_pressed", "grip_touch",
	"grip_pressed", "thumb_buttons", "thumb_up"]
## Rest-relative copy property of each finger, in the order of [constant GXDKBoneProfile.FINGERS].
const REST_RELATIVE_PROPERTIES: Array[String] = [
	"thumb_rest_relative", "fingers_rest_relative", "fingers_rest_relative",
	"fingers_rest_relative", "fingers_rest_relative"]
#endregion


#region Export variables
@export_group("Poses")
## Relaxed hand, touching nothing (closure 0). Empty = the kit's.
@export var relaxed_pose: GXDKFingerPoses
## Fingers resting on the controller (closure 0.5). Empty = the kit's.
@export var controller_pose: GXDKFingerPoses
## Trigger and grip fully pressed (closure 1). Empty = the kit's.
@export var closed_pose: GXDKFingerPoses
## Every finger wrapping what is held. Empty = the kit's.
@export var grab_pose: GXDKFingerPoses
## Only its thumb is used: the thumb lifted (a thumbs up) while the grip is pressed and the thumb
## is away from the controller. Empty = no thumb up (the thumb rests on the controller's side).
@export var thumb_up_pose: GXDKFingerPoses

## Fingers set apart in one controller state: state name (one of [constant STATE_NAMES]) -> a
## pose whose enabled fingers ([member GXDKFingerPoses.index_enabled]…) the game shows in that
## state instead of the ones they would take there. Only the fingers that state does not move
## are used (the index is not used in "trigger_touch": its index is [member controller_pose]'s).
## Empty = every finger takes its closure's pose, as before.
@export var state_poses: Dictionary[String, GXDKFingerPoses] = {}

@export_group("Roll")
## Roll of the thumb's metacarpal, proximal and distal about their own axis (right hand; the
## left one is mirrored). Only on an avatar ([GXDKArmsModifier3D]).
@export_custom(PROPERTY_HINT_RANGE, "-90,90,0.5,radians_as_degrees") var thumb_roll := Vector3.ZERO
## Roll of the index's base, middle and tip phalanx about their own axis.
@export_custom(PROPERTY_HINT_RANGE, "-90,90,0.5,radians_as_degrees") var index_roll := Vector3.ZERO
## Roll of the middle finger's base, middle and tip phalanx about their own axis.
@export_custom(PROPERTY_HINT_RANGE, "-90,90,0.5,radians_as_degrees") var middle_roll := Vector3.ZERO
## Roll of the ring finger's base, middle and tip phalanx about their own axis.
@export_custom(PROPERTY_HINT_RANGE, "-90,90,0.5,radians_as_degrees") var ring_roll := Vector3.ZERO
## Roll of the little finger's base, middle and tip phalanx about their own axis.
@export_custom(PROPERTY_HINT_RANGE, "-90,90,0.5,radians_as_degrees") var little_roll := Vector3.ZERO

@export_group("Copy")
## How the avatar's thumb copies the GXDK one ([GXDKArmsModifier3D]): 0 points each phalanx
## where the GXDK one points (relative to the palm); 1 turns it from its own rest as the GXDK one
## turns from its rest, twist included. For thumbs that rest far from the GXDK one.
@export_range(0.0, 1.0, 0.01) var thumb_rest_relative := 0.0
## Like [member thumb_rest_relative], for the index, middle, ring and little fingers.
@export_range(0.0, 1.0, 0.01) var fingers_rest_relative := 0.0

@export_group("Skin")
## Optional: the hand's skin weights computed again from its finger bones ([GXDKHandSkin], a
## file of the game made with the "GXDK Finger Poses" dock). [GXDKPlayerAvatar] applies it to
## its model when it builds it; the imported model is not changed. Empty = the model's own
## weights.
@export var hand_skin: GXDKHandSkin
#endregion


#region Public functions
## This profile's pose [param pose_name] (one of [constant POSE_NAMES]), or null if it has none.
func get_pose(pose_name: String) -> GXDKFingerPoses:
	return get(pose_name + "_pose") as GXDKFingerPoses


## This profile's pose [param pose_name] or, if it has none, the kit's (the kit's thumb up is
## only a starting point for editing one: in game, no [member thumb_up_pose] = no thumb up).
func get_pose_or_default(pose_name: String) -> GXDKFingerPoses:
	var p := get_pose(pose_name)
	return p if p else get_default_pose(pose_name)


## Sets the pose [param pose_name] (null = the kit's).
func set_pose(pose_name: String, poses: GXDKFingerPoses) -> void:
	set(pose_name + "_pose", poses)


## The pose of controller state [param state_name] (one of [constant STATE_NAMES]) in
## [member state_poses], or null.
func get_state_pose(state_name: String) -> GXDKFingerPoses:
	return state_poses.get(state_name) as GXDKFingerPoses


## true if finger [param finger] (index in [constant GXDKBoneProfile.FINGERS]) is set apart in
## controller state [param state_name] ([member state_poses]).
func has_state_finger(state_name: String, finger: int) -> bool:
	var p := get_state_pose(state_name)
	return p != null and bool(p.get(GXDKFingerPoseSolver.ENABLED_PROPERTIES[finger]))


## Roll of finger [param finger] (index in [constant GXDKBoneProfile.FINGERS]) for side
## [param side] (0 left, 1 right): the left one mirrored.
func get_roll(finger: int, side := 1) -> Vector3:
	var r: Vector3 = get(ROLL_PROPERTIES[finger])
	return r if side == 1 else -r


## true if some finger has a roll.
func has_roll() -> bool:
	for p in ROLL_PROPERTIES:
		if not (get(p) as Vector3).is_zero_approx():
			return true
	return false


## How much finger [param finger] (index in [constant GXDKBoneProfile.FINGERS]) is copied from
## its rest (0..1, see [member thumb_rest_relative]).
func get_rest_relative(finger: int) -> float:
	return clampf(get(REST_RELATIVE_PROPERTIES[finger]), 0.0, 1.0)


## The kit's pose [param pose_name] (one of [constant POSE_NAMES]).
static func get_default_pose(pose_name: String) -> GXDKFingerPoses:
	return load(DEFAULT_POSES[pose_name]) as GXDKFingerPoses
#endregion
