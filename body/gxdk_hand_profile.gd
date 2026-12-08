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
## [GXDKPlayerAvatar] takes one per model ([member GXDKPlayerAvatar.arms_hand_profile],
## [member GXDKPlayerAvatar.body_hand_profile]) and passes it to the hands and the arms;
## [member GXDKAvatarCollisionHand.finger_profile] is the one of the GXDK hand. The editor's
## "GXDK Finger Poses" dock creates and edits them on the model itself.


#region Constants
## The poses of a profile, in closure order; the last one is the one used while holding.
const POSE_NAMES: Array[String] = ["relaxed", "controller", "closed", "grab"]
## The kit's poses, used where a profile has none.
const DEFAULT_POSES := {
	"relaxed": "res://addons/gxdk_advance/body/poses/gxdk_fingers_relaxed.tres",
	"controller": "res://addons/gxdk_advance/body/poses/gxdk_fingers_on_controller.tres",
	"closed": "res://addons/gxdk_advance/body/poses/gxdk_fingers_closed.tres",
	"grab": "res://addons/gxdk_advance/body/poses/gxdk_fingers_grab.tres",
}
## Roll properties, in the order of [constant GXDKBoneProfile.FINGERS].
const ROLL_PROPERTIES: Array[String] = [
	"thumb_roll", "index_roll", "middle_roll", "ring_roll", "little_roll"]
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
#endregion


#region Public functions
## This profile's pose [param pose_name] (one of [constant POSE_NAMES]), or null if it has none.
func get_pose(pose_name: String) -> GXDKFingerPoses:
	return get(pose_name + "_pose") as GXDKFingerPoses


## This profile's pose [param pose_name] or, if it has none, the kit's.
func get_pose_or_default(pose_name: String) -> GXDKFingerPoses:
	var p := get_pose(pose_name)
	return p if p else get_default_pose(pose_name)


## Sets the pose [param pose_name] (null = the kit's).
func set_pose(pose_name: String, poses: GXDKFingerPoses) -> void:
	set(pose_name + "_pose", poses)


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


## The kit's pose [param pose_name] (one of [constant POSE_NAMES]).
static func get_default_pose(pose_name: String) -> GXDKFingerPoses:
	return load(DEFAULT_POSES[pose_name]) as GXDKFingerPoses
#endregion
