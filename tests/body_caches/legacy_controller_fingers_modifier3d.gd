#-------------------------------------------------------------------------------
# legacy_controller_fingers_modifier3d.gd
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

# Copy of GXDKControllerFingersModifier3D as it was before fork issue #85 (per-frame caches).
# test_body_caches runs it next to the current class and requires the same output, bit for bit.
extends SkeletonModifier3D

## GXDK Controller Fingers Modifier
##
## Fingers of the GXDK hand when playing with controllers (no hand tracking).
##
## With controllers, GXDK only curls the index with the trigger and the other three with the
## grip: the thumb never moves and, when grabbing something with the grip button, the index stays
## straight, pointing. This modifier goes on the GXDK hand's skeleton after GXDK's (set by
## [GXDKAvatarCollisionHand]) and moves each finger from its controller sensor:[br]
## - [b]thumb:[/b] closes halfway ([member thumb_closure]) when touching the stick, the buttons or
##   the thumb rest ([member thumb_touch_actions]); less when only near
##   ([member thumb_proximity_action]).[br]
## - [b]index:[/b] goes to the trigger when touching or nearing it and curls in proportion to how
##   much it is pressed ([member trigger_action]).[br]
## - [b]middle, ring and little:[/b] curl in proportion to the grip
##   ([member grip_action]).[br]
## Each finger has a [b]closure[/b] from 0 to 1 that goes through three [GXDKFingerPoses]
## (editable in the inspector): [member relaxed_pose] (0), [member controller_pose] (0.5, the
## fingers on the controller) and [member closed_pose] (1). The closure is smoothed over time
## ([member blend_speed], [member thumb_blend_speed]), so there are no jumps even though the
## capacitive signals are yes-or-no. With something held, every finger goes to
## [member grab_pose] and the avatar's stop when touching it
## ([member GXDKArmsModifier3D.fingers_touch]). If the hand carries finger poses
## ([method GXDKCollisionHand.get_current_finger_poses]: the grabbed [GXDKGrabPoint]'s, a target
## override's or its own), GXDK's rule.[br]
## It does not depend on whether a controller model is shown: the fingers are the same with it
## and without it, on the GXDK hand and on the avatar's (which copies them from this skeleton).
## With hand tracking it does nothing (the hand the Meta Quest derives from the controller counts
## as controllers, [method GXDKAvatarCollisionHand.is_controller_hand]). An action that is not in
## the action map is 0.[br]
## With [member thumb_up_pose] the thumb lifts (a thumbs up) while the grip is pressed and the
## thumb is away from the controller: only on controllers whose thumb proximity sensor has given
## a signal ([member thumb_proximity_action]); on the others the thumb rests on the controller's
## side as before. The poses' thumb twist ([member GXDKFingerPoses.thumb_metacarpal_twist]) turns
## the thumb's metacarpal about itself.[br]
## The poses can come from a [GXDKHandProfile] ([method use_profile]), made for a hand model
## with the editor's "GXDK Finger Poses" dock, which previews them with [method pose_fingers]: the
## same blend the game uses.


#region Constants
const PREFIXES := ["Left", "Right"]
const FINGERS := ["thumb", "index", "middle", "ring", "little"]
## GXDK bones of each finger (without a side): the first one carries the spread.
const BONES := {
	"thumb": ["ThumbMetacarpal", "ThumbProximal", "ThumbDistal"],
	"index": ["IndexProximal", "IndexIntermediate", "IndexDistal"],
	"middle": ["MiddleProximal", "MiddleIntermediate", "MiddleDistal"],
	"ring": ["RingProximal", "RingIntermediate", "RingDistal"],
	"little": ["LittleProximal", "LittleIntermediate", "LittleDistal"],
}
## Closure at which a finger is at [member controller_pose].
const ON_CONTROLLER := 0.5
#endregion


#region Export variables
@export_group("Poses")
## Relaxed hand, touching nothing (closure 0).
@export var relaxed_pose: GXDKFingerPoses = preload(
		"res://addons/gxdk_advance/body/poses/gxdk_fingers_relaxed.tres")
## Fingers resting on the controller (closure 0.5).
@export var controller_pose: GXDKFingerPoses = preload(
		"res://addons/gxdk_advance/body/poses/gxdk_fingers_on_controller.tres")
## Trigger and grip fully pressed (closure 1).
@export var closed_pose: GXDKFingerPoses = preload(
		"res://addons/gxdk_advance/body/poses/gxdk_fingers_closed.tres")
## Every finger wrapping what is held.
@export var grab_pose: GXDKFingerPoses = preload(
		"res://addons/gxdk_advance/body/poses/gxdk_fingers_grab.tres")
## Thumb lifted while the grip is pressed and the thumb is away from the controller (only its
## thumb is used). Empty = no thumb up.
@export var thumb_up_pose: GXDKFingerPoses

@export_group("Actions")
## Trigger (float 0..1): curls the index.
@export var trigger_action := "trigger"
## Grip (float 0..1): curls middle, ring and little.
@export var grip_action := "grip"
## Capacitive trigger touch (bool): the index goes to the trigger.
@export var trigger_touch_action := "trigger_touch"
## Proximity of the index to the trigger (bool; [code]/input/trigger/proximity_fb[/code] of the
## Touch or [code]/input/trigger/proximity[/code] of the Touch Plus).
@export var trigger_proximity_action := "trigger_proximity"
## Index bent over the trigger without pressing it (float; [code]/input/trigger_curl/value[/code]
## of the Touch Plus and the Touch Pro).
@export var trigger_curl_action := "trigger_curl"
## Capacitive thumb touches (bool): one is enough. The [code]thumb_touch[/code] of an action map
## that joins them all and those of Godot's default action map are valid.
@export var thumb_touch_actions: PackedStringArray = [
	"thumb_touch", "thumbrest_touch", "primary_touch", "ax_touch", "by_touch"]
## Proximity of the thumb to the controller's face (bool; [code]/input/thumb_fb/proximity_fb[/code]
## of the Touch or [code]/input/thumb_resting_surfaces/proximity[/code] of the Touch Plus).
@export var thumb_proximity_action := "thumb_proximity"

@export_group("Response")
## Trigger response (input 0..1 on X, output 0..1 on Y). Without a curve, linear.
@export var trigger_curve: Curve
## Grip response (input 0..1 on X, output 0..1 on Y). Without a curve, linear.
@export var grip_curve: Curve
## Thumb closure when touching the controller: 0.5 is [member controller_pose] (halfway); beyond
## it goes towards [member closed_pose].
@export_range(0.0, 1.0, 0.01) var thumb_closure := ON_CONTROLLER
## Fraction of [member thumb_closure] with the thumb only near the controller.
@export_range(0.0, 1.0, 0.01) var thumb_proximity_weight := 0.5
## Fraction of [member thumb_closure] with the grip fully pressed and the thumb touching nothing
## (the thumb rests on the side of the controller).
@export_range(0.0, 1.0, 0.01) var thumb_grip_weight := 0.5
## Fraction of the index's way to the trigger when only near it.
@export_range(0.0, 1.0, 0.01) var trigger_proximity_weight := 0.5
## While the controller has never given the trigger touch (no sensor or the action is not in the
## action map), fraction of the index's way to the trigger with the grip fully pressed.
@export_range(0.0, 1.0, 0.01) var grip_index_fallback := 0.7
## Speed (1/s) at which the index, middle, ring and little follow their closure.
## 0 = no smoothing.
@export_range(0.0, 60.0, 0.1) var blend_speed := 18.0
## Speed (1/s) of the thumb, slower: its signals are yes-or-no.
@export_range(0.0, 60.0, 0.1) var thumb_blend_speed := 10.0
#endregion


#region Public variables
## GXDK hand the buttons and what is held are read from.
var hand: GXDKCollisionHand
#endregion


#region Private variables
var _bones := {}                   # finger -> [bone indices]
var _bones_of: Skeleton3D
var _target := {}                  # finger -> closure requested by the controllers (0..1)
var _closure := {}                 # finger -> smoothed closure
var _held := 0.0                   # grab_pose weight, smoothed
var _trigger_touch_seen := false
var _thumb_proximity_seen := false
var _twist := 0.0                  # thumb twist of the last pose applied
var _smoothing := false            # false: the next pose jumps to the target
#endregion


#region Public functions
## Smoothed closure of [param finger] ([code]thumb[/code], [code]index[/code],
## [code]middle[/code], [code]ring[/code], [code]little[/code]): 0 relaxed,
## [constant ON_CONTROLLER] on the controller, 1 closed. Without counting [member grab_pose].
func get_finger_closure(finger: String) -> float:
	return _closure.get(finger, 0.0)


## Closure the controllers now request for [param finger], before smoothing.
func get_target_closure(finger: String) -> float:
	return _target.get(finger, 0.0)


## Smoothed weight of [member grab_pose] (1 with something held).
func get_held_weight() -> float:
	return _held


## Twist of the thumb's metacarpal ([member GXDKFingerPoses.thumb_metacarpal_twist], right hand)
## in the last pose this modifier applied; 0 if it applied none.
func get_thumb_twist() -> float:
	return _twist


## The poses of [param profile] (the kit's where it has none; null = all the kit's). Its
## [member GXDKHandProfile.thumb_up_pose] only if it has one: the kit's is not used in game.
func use_profile(profile: GXDKHandProfile) -> void:
	for pose_name: String in GXDKHandProfile.POSE_NAMES:
		var p: GXDKFingerPoses = profile.get_pose(pose_name) if profile else null
		if pose_name == "thumb_up":
			thumb_up_pose = p
		else:
			set(pose_name + "_pose", p if p else GXDKHandProfile.get_default_pose(pose_name))


## Poses the fingers of side [param side] (0 left, 1 right) of a GXDK hand skeleton
## [param skel] as this modifier does in game, without reading the controllers or smoothing:
## [param closures] is finger -> closure (0 relaxed, [constant ON_CONTROLLER] on the controller,
## 1 closed; a missing finger is 0), with [code]"thumb_up"[/code] the weight of
## [member thumb_up_pose], and [param held], the weight of [member grab_pose]. For previews and
## tests (the editor's "GXDK Finger Poses" dock).
func pose_fingers(skel: Skeleton3D, side: int, closures: Dictionary, held := 0.0) -> void:
	var bones := _find_bones(skel, side)
	for d: String in FINGERS:
		var v := _blend(d, closures.get(d, 0.0), closures.get("thumb_up", 0.0), held)
		_apply(skel, side, bones[d], d, v)


## Closures the controllers request (finger -> 0..1) for these inputs, already through the
## curves. [param trigger_on] is how close the index is to the trigger (touch, proximity, the
## Touch Plus curl); [param thumb_on], the same for the thumb. [param thumb_away] (0..1) is how
## sure it is that the thumb is off the controller (its proximity sensor says so): with the grip
## pressed and a [member thumb_up_pose], [code]"thumb_up"[/code] is its weight.
func compute_closures(trigger: float, grip: float, trigger_on: float,
		thumb_on: float, thumb_away := 0.0) -> Dictionary:
	trigger = clampf(trigger, 0.0, 1.0)
	grip = clampf(grip, 0.0, 1.0)
	var on := clampf(maxf(trigger_on, trigger), 0.0, 1.0)
	var thumb := maxf(clampf(thumb_on, 0.0, 1.0), thumb_grip_weight * grip)
	var three := grip
	return {
		"thumb": thumb_closure * thumb,
		"index": ON_CONTROLLER * on + (1.0 - ON_CONTROLLER) * trigger,
		"middle": three,
		"ring": three,
		"little": three,
		"thumb_up": grip * clampf(thumb_away, 0.0, 1.0) if thumb_up_pose else 0.0,
	}
#endregion


#region Private functions
# Smooths with the engine's delta (it follows Engine.time_scale), not the wall clock.
func _process_modification_with_delta(delta: float) -> void:
	var skel := get_skeleton()
	if skel == null or hand == null or hand.get_is_hand_tracking():
		_smoothing = false
		return
	if _bones_of != skel:
		_bones_of = skel
		_bones = _find_bones(skel, hand.hand)
	var pickup := hand.get("_pickup") as GXDKPickup
	# With finger poses on the hand (the grabbed GXDKGrabPoint's, another override's or its
	# own), GXDK's rule.
	if hand.get_current_finger_poses():
		return
	_target = _read_targets()
	var dt := clampf(delta, 0.0, 0.1) if _smoothing else -1.0
	_smoothing = true
	var held := 1.0 if pickup and pickup.has_picked_up() else 0.0
	_held = _smooth(_held, held, blend_speed, dt)
	for d: String in _target:
		var speed := thumb_blend_speed if d.begins_with("thumb") else blend_speed
		_closure[d] = _smooth(_closure.get(d, _target[d]), _target[d], speed, dt)
	for d: String in FINGERS:
		var v := _blend(d, _closure[d], _closure["thumb_up"], _held)
		_apply(skel, hand.hand, _bones[d], d, v)


# Finger -> indices of its bones in [param skel] for side [param side] (-1 if missing).
static func _find_bones(skel: Skeleton3D, side: int) -> Dictionary:
	var r := {}
	for d: String in FINGERS:
		var list: Array[int] = []
		for b: String in BONES[d]:
			list.append(skel.find_bone(PREFIXES[side] + b))
		r[d] = list
	return r


# Reads the controllers and returns each finger's requested closure.
func _read_targets() -> Dictionary:
	var trigger := _response(trigger_curve, _value(trigger_action))
	var grip := _response(grip_curve, _value(grip_action))
	var touch := _value(trigger_touch_action)
	if touch > 0.0:
		_trigger_touch_seen = true
	var trigger_on := maxf(touch, _value(trigger_curl_action))
	trigger_on = maxf(trigger_on, trigger_proximity_weight * _value(trigger_proximity_action))
	if not _trigger_touch_seen:
		trigger_on = maxf(trigger_on, grip_index_fallback * grip)
	var near := _value(thumb_proximity_action)
	if near > 0.0:
		_thumb_proximity_seen = true
	var thumb_on := thumb_proximity_weight * near
	var touch_any := near
	for a: String in thumb_touch_actions:
		var v := _value(a)
		thumb_on = maxf(thumb_on, v)
		touch_any = maxf(touch_any, v)
	var away := 1.0 - touch_any if _thumb_proximity_seen else 0.0
	return compute_closures(trigger, grip, trigger_on, thumb_on, away)


func _value(action: String) -> float:
	if action == "":
		return 0.0
	var v: Variant = hand.get_input(action)
	if v is float:
		return clampf(v, 0.0, 1.0)
	if v is bool:
		return 1.0 if v else 0.0
	return 0.0


static func _response(curve: Curve, v: float) -> float:
	return clampf(curve.sample_baked(v), 0.0, 1.0) if curve else v


# Moves [param current] towards [param target] at speed [param speed]; dt < 0 = at once.
static func _smooth(current: float, target: float, speed: float, dt: float) -> float:
	if dt < 0.0 or speed <= 0.0:
		return target
	return lerpf(current, target, 1.0 - exp(-speed * dt))


# Values of [param d] (see [method _pose]) with closure [param c], the thumb up at [param up]
# and holding at [param held]. The thumb's twist of the result is kept for get_thumb_twist().
func _blend(d: String, c: float, up: float, held: float) -> Array:
	var v := _path(d, c)
	if d == "thumb" and up > 0.0 and thumb_up_pose:
		v = _mix(v, _pose(thumb_up_pose, d), up)
	v = _mix(v, _pose(grab_pose, d), held)
	if d == "thumb":
		_twist = v[1]
	return v


# Values of [param d] with closure [param c]: from relaxed to controller up to ON_CONTROLLER and
# from controller to closed after that.
func _path(d: String, c: float) -> Array:
	if c <= ON_CONTROLLER:
		return _mix(_pose(relaxed_pose, d), _pose(controller_pose, d), c / ON_CONTROLLER)
	return _mix(_pose(controller_pose, d), _pose(closed_pose, d),
		(c - ON_CONTROLLER) / (1.0 - ON_CONTROLLER))


static func _mix(a: Array, b: Array, t: float) -> Array:
	return [(a[0] as Vector4).lerp(b[0], t), lerpf(a[1], b[1], t)]


## Values of a finger in a pose (as [GXDKFingerPosesModifier3D] reads them):
## [code][Vector4(spread, three curls), twist][/code]; the twist is the thumb's metacarpal one.
static func _pose(p: GXDKFingerPoses, d: String) -> Array:
	if p == null:
		return [Vector4(), 0.0]
	if d == "thumb":
		return [Vector4(p.thumb_spread, p.thumb_metacarpal_curl, p.thumb_proximal_curl,
			p.thumb_distal_curl), p.thumb_metacarpal_twist]
	return [Vector4(p.get(d + "_spread"), p.get(d + "_proximal_curl"),
		p.get(d + "_intermediate_curl"), p.get(d + "_distal_curl")), 0.0]


## Like [GXDKFingerPosesModifier3D]: from rest, turns about X (curl) and the spread about X
## (thumb) or Z (the rest), with each hand's sign, and the thumb's metacarpal about its own -Y
## (twist: positive turns its pad towards the fingers).
static func _apply(skel: Skeleton3D, hand_side: int, bones: Array[int], d: String,
		values: Array) -> void:
	var side := 1.0 if hand_side == 1 else -1.0
	var v: Vector4 = values[0]
	for k in bones.size():
		var i := bones[k]
		if i < 0:
			continue
		var b := skel.get_bone_rest(i).basis
		if k == 0:
			if d == "thumb":
				b = b.rotated(Vector3(1.0, 0.0, 0.0), v.x)
				b = b.rotated(Vector3(0.0, 0.0, 1.0), v.y * side)
				b = b * Basis(Vector3(0.0, -1.0, 0.0), (values[1] as float) * side)
			else:
				b = b.rotated(Vector3(0.0, 0.0, 1.0), v.x * side)
				b = b.rotated(Vector3(1.0, 0.0, 0.0), v.y)
		else:
			b = b.rotated(Vector3(1.0, 0.0, 0.0), v[k + 1])
		skel.set_bone_pose_rotation(i, b.get_rotation_quaternion())
#endregion
