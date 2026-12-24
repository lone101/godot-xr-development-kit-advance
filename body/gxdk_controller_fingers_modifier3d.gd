#-------------------------------------------------------------------------------
# gxdk_controller_fingers_modifier3d.gd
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

class_name GXDKControllerFingersModifier3D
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
## same blend the game uses.[br]
## In each controller state the fingers it does not move take the pose their own closure is at;
## [member state_poses] can set them apart in one of [constant STATES] (with the thumb up, the
## index curled), with a weight that comes from the controller's inputs, smoothed as the closures
## are: 1 in that state, 0 in every other one of [constant STATES] and at rest, and continuous in
## between (each input it depends on fades over [constant INPUT_REACH]). Where several states
## weigh at once their values are averaged.[br]
## The values of the poses are read once and kept (KIT-49): again when a pose is assigned or emits
## [signal Resource.changed]. A pose whose properties are edited while playing is seen after
## [method Resource.emit_changed] on it or after assigning it again.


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
## The controller states in which [member state_poses] can set the fingers they do not move
## (names as [constant GXDKHandProfile.STATE_NAMES]): name, the inputs that give the state (as
## [method compute_closures] takes them: trigger, grip, index on the trigger, thumb on the
## controller, thumb away from it), the fingers it moves (indices in [constant FINGERS], whose
## values are those of the closure poses) and the inputs that tell it apart from the others.
const STATES: Array = [
	["trigger_touch", [0.0, 0.0, 1.0, 0.0, 0.0], [1], [0, 2]],
	["trigger_pressed", [1.0, 0.0, 1.0, 0.0, 0.0], [1], [0]],
	["grip_touch", [0.0, 0.5, 0.0, 0.0, 0.0], [2, 3, 4], [1]],
	["grip_pressed", [0.0, 1.0, 0.0, 0.0, 0.0], [2, 3, 4], [1, 4]],
	["thumb_buttons", [0.0, 0.0, 0.0, 1.0, 0.0], [0], [3]],
	["thumb_up", [0.0, 1.0, 0.0, 0.0, 1.0], [0], [1, 4]],
]
## The inputs (indices as in [constant STATES]) that move each finger, in [constant FINGERS]
## order: a finger set apart in a state follows its own input again when it leaves the state's
## value (the index of "thumb_up" goes to the trigger when it touches it).
const FINGER_INPUTS: Array = [[3, 4], [0, 2], [1], [1], [1]]
## How far each input (as in [constant STATES]) is from a state's value when that state's
## weight reaches 0: the grip has a state halfway.
const INPUT_REACH: Array[float] = [1.0, 0.5, 1.0, 1.0, 1.0]
#endregion


#region Export variables
@export_group("Poses")
## Relaxed hand, touching nothing (closure 0).
@export var relaxed_pose: GXDKFingerPoses = preload(
		"res://addons/gxdk_advance/body/poses/gxdk_fingers_relaxed.tres"):
	set(value):
		relaxed_pose = value
		_poses_dirty = true
## Fingers resting on the controller (closure 0.5).
@export var controller_pose: GXDKFingerPoses = preload(
		"res://addons/gxdk_advance/body/poses/gxdk_fingers_on_controller.tres"):
	set(value):
		controller_pose = value
		_poses_dirty = true
## Trigger and grip fully pressed (closure 1).
@export var closed_pose: GXDKFingerPoses = preload(
		"res://addons/gxdk_advance/body/poses/gxdk_fingers_closed.tres"):
	set(value):
		closed_pose = value
		_poses_dirty = true
## Every finger wrapping what is held.
@export var grab_pose: GXDKFingerPoses = preload(
		"res://addons/gxdk_advance/body/poses/gxdk_fingers_grab.tres"):
	set(value):
		grab_pose = value
		_poses_dirty = true
## Thumb lifted while the grip is pressed and the thumb is away from the controller (only its
## thumb is used). Empty = no thumb up.
@export var thumb_up_pose: GXDKFingerPoses:
	set(value):
		thumb_up_pose = value
		_poses_dirty = true
## Fingers set apart in one of [constant STATES] (see [member GXDKHandProfile.state_poses]):
## state name -> pose whose enabled fingers it shows in that state.
@export var state_poses: Dictionary[String, GXDKFingerPoses] = {}:
	set(value):
		state_poses = value
		_poses_dirty = true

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
var _bones := []                   # per finger (FINGERS order): Array[int] of its bone indices
var _bones_of: Skeleton3D
var _bones_version := -1
# Per finger (FINGERS order), then the thumb up's weight and then the five inputs of STATES:
# requested by the controllers (0..1) and smoothed.
var _target: Array[float] = []
var _closure: Array[float] = []
# For pose_fingers(): the same from a closures dictionary.
var _preview: Array[float] = []
# The poses' values, per pose (relaxed, controller, closed, grab, thumb up) and finger: index
# 5 * pose + finger. _poses_dirty: to read again (a pose was assigned or changed).
var _pose_values: Array[Vector4] = []
var _pose_twists: Array[float] = []
var _poses_dirty := true
# Per state of STATES and finger (index 5 * state + finger): set apart, its values and twist,
# and the inputs its weight depends on. _state_fingers: per finger, set apart in some state.
var _state_on: Array[bool] = []
var _state_values: Array[Vector4] = []
var _state_twists: Array[float] = []
var _state_inputs: Array[PackedInt32Array] = []
var _state_fingers: Array[bool] = [false, false, false, false, false]
var _held := 0.0                   # grab_pose weight, smoothed
var _trigger_touch_seen := false
var _thumb_proximity_seen := false
var _twist := 0.0                  # thumb twist of the last pose applied
var _blend_twist := 0.0            # twist of the last _blend()
var _smoothing := false            # false: the next pose jumps to the target
#endregion


#region Public functions
## Smoothed closure of [param finger] ([code]thumb[/code], [code]index[/code],
## [code]middle[/code], [code]ring[/code], [code]little[/code]): 0 relaxed,
## [constant ON_CONTROLLER] on the controller, 1 closed. Without counting [member grab_pose].
func get_finger_closure(finger: String) -> float:
	var f := _closure_index(finger)
	return _closure[f] if f >= 0 else 0.0


## Closure the controllers now request for [param finger], before smoothing.
func get_target_closure(finger: String) -> float:
	var f := _closure_index(finger)
	return _target[f] if f >= 0 else 0.0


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
	var states: Dictionary[String, GXDKFingerPoses] = {}
	if profile:
		states = profile.state_poses
	state_poses = states


## Poses the fingers of side [param side] (0 left, 1 right) of a GXDK hand skeleton
## [param skel] as this modifier does in game, without reading the controllers or smoothing:
## [param closures] is finger -> closure (0 relaxed, [constant ON_CONTROLLER] on the controller,
## 1 closed; a missing finger is 0), with [code]"thumb_up"[/code] the weight of
## [member thumb_up_pose] and [code]"inputs"[/code] the five inputs of [constant STATES] (as
## [method compute_closures] gives them; missing = all 0: no state of [member state_poses]), and
## [param held], the weight of [member grab_pose]. For previews and tests (the editor's
## "GXDK Finger Poses" dock).
func pose_fingers(skel: Skeleton3D, side: int, closures: Dictionary, held := 0.0) -> void:
	var bones := _find_bones(skel, side)
	_read_poses()
	_preview_from(closures)
	for f in FINGERS.size():
		_pose_finger(skel, side, bones[f], f, _preview, held)


## Values finger [param f] (index in [constant FINGERS]) takes for [param closures] and
## [param held] (as [method pose_fingers] takes them): [code][spread, curls…, twist][/code] in
## radians as [GXDKFingerPoses] has them (the base, middle and tip curl; the thumb's metacarpal,
## proximal and distal; the twist only on the thumb, 0 on the others).
func get_finger_values(f: int, closures: Dictionary, held := 0.0) -> PackedFloat32Array:
	_read_poses()
	_preview_from(closures)
	var v := _blend(f, _preview, held)
	return PackedFloat32Array([v.x, v.y, v.z, v.w, _blend_twist])


## Closures the controllers request (finger -> 0..1) for these inputs, already through the
## curves. [param trigger_on] is how close the index is to the trigger (touch, proximity, the
## Touch Plus curl); [param thumb_on], the same for the thumb. [param thumb_away] (0..1) is how
## sure it is that the thumb is off the controller (its proximity sensor says so): with the grip
## pressed and a [member thumb_up_pose], [code]"thumb_up"[/code] is its weight;
## [code]"inputs"[/code], the five inputs (clamped) that weigh the states of [member state_poses].
func compute_closures(trigger: float, grip: float, trigger_on: float,
		thumb_on: float, thumb_away := 0.0) -> Dictionary:
	var c: Array[float] = []
	c.resize(11)
	_closures_into(trigger, grip, trigger_on, thumb_on, thumb_away, c)
	return {"thumb": c[0], "index": c[1], "middle": c[2], "ring": c[3], "little": c[4],
		"thumb_up": c[5], "inputs": c.slice(6)}
#endregion


#region Private functions
func _init() -> void:
	_target.resize(11)
	_closure.resize(11)
	_preview.resize(11)


# Smooths with the engine's delta (it follows Engine.time_scale), not the wall clock.
func _process_modification_with_delta(delta: float) -> void:
	var skel := get_skeleton()
	if skel == null or hand == null or hand.get_is_hand_tracking():
		_smoothing = false
		return
	if _bones_of != skel or _bones_version != skel.get_version():
		_bones_of = skel
		_bones_version = skel.get_version()
		_bones = _find_bones(skel, hand.hand)
	var pickup := hand.get("_pickup") as GXDKPickup
	# With finger poses on the hand (the grabbed GXDKGrabPoint's, another override's or its
	# own), GXDK's rule.
	if hand.get_current_finger_poses():
		return
	_read_targets()
	var dt := clampf(delta, 0.0, 0.1) if _smoothing else -1.0
	_smoothing = true
	var held := 1.0 if pickup and pickup.has_picked_up() else 0.0
	_held = _smooth(_held, held, blend_speed, dt)
	# The first frame (dt < 0) takes the target.
	for f in _target.size():
		var speed := thumb_blend_speed if f == 0 or f == 5 or f >= 9 else blend_speed
		_closure[f] = _smooth(_closure[f], _target[f], speed, dt)
	if _poses_dirty:
		_read_poses()
	for f in FINGERS.size():
		_pose_finger(skel, hand.hand, _bones[f], f, _closure, _held)


# Per finger (FINGERS order), the indices of its bones in [param skel] for side [param side] (-1
# if missing).
static func _find_bones(skel: Skeleton3D, side: int) -> Array:
	var r := []
	for d: String in FINGERS:
		var list: Array[int] = []
		for b: String in BONES[d]:
			list.append(skel.find_bone(PREFIXES[side] + b))
		r.append(list)
	return r


# Index of [param finger] in _target and _closure ("thumb_up" is the last one), or -1.
static func _closure_index(finger: String) -> int:
	return 5 if finger == "thumb_up" else FINGERS.find(finger)


# Closures of compute_closures() into [param out] (FINGERS order, then "thumb_up", then the five
# inputs of STATES).
func _closures_into(trigger: float, grip: float, trigger_on: float, thumb_on: float,
		thumb_away: float, out: Array[float]) -> void:
	trigger = clampf(trigger, 0.0, 1.0)
	grip = clampf(grip, 0.0, 1.0)
	var on := clampf(maxf(trigger_on, trigger), 0.0, 1.0)
	var thumb := maxf(clampf(thumb_on, 0.0, 1.0), thumb_grip_weight * grip)
	out[0] = thumb_closure * thumb
	out[1] = ON_CONTROLLER * on + (1.0 - ON_CONTROLLER) * trigger
	out[2] = grip
	out[3] = grip
	out[4] = grip
	out[5] = grip * clampf(thumb_away, 0.0, 1.0) if thumb_up_pose else 0.0
	out[6] = trigger
	out[7] = grip
	out[8] = clampf(trigger_on, 0.0, 1.0)
	out[9] = clampf(thumb_on, 0.0, 1.0)
	out[10] = clampf(thumb_away, 0.0, 1.0)


# Reads the controllers into _target: each finger's requested closure.
func _read_targets() -> void:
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
	_closures_into(trigger, grip, trigger_on, thumb_on, away, _target)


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


# Reads the values of the poses into _pose_values and _pose_twists, and watches them: one that
# emits changed is read again before the next frame.
func _read_poses() -> void:
	_poses_dirty = false
	_pose_values.resize(25)
	_pose_twists.resize(25)
	var poses: Array[GXDKFingerPoses] = [relaxed_pose, controller_pose, closed_pose, grab_pose,
		thumb_up_pose]
	for k in poses.size():
		var p := poses[k]
		if p and not p.changed.is_connected(_on_pose_changed):
			p.changed.connect(_on_pose_changed)
		for f in FINGERS.size():
			var d: String = FINGERS[f]
			var v := Vector4()
			var twist := 0.0
			if p and d == "thumb":
				v = Vector4(p.thumb_spread, p.thumb_metacarpal_curl, p.thumb_proximal_curl,
					p.thumb_distal_curl)
				twist = p.thumb_metacarpal_twist
			elif p:
				v = Vector4(p.get(d + "_spread"), p.get(d + "_proximal_curl"),
					p.get(d + "_intermediate_curl"), p.get(d + "_distal_curl"))
			_pose_values[5 * k + f] = v
			_pose_twists[5 * k + f] = twist
	_read_state_poses()


# Reads state_poses into the _state_* arrays: only the fingers each state does not move, and the
# thumb up's only with a thumb_up_pose (without it there is no thumb up).
func _read_state_poses() -> void:
	var n := 5 * STATES.size()
	_state_on.resize(n)
	_state_values.resize(n)
	_state_twists.resize(n)
	_state_inputs.resize(n)
	_state_fingers.fill(false)
	for s in STATES.size():
		var st: Array = STATES[s]
		var p: GXDKFingerPoses = state_poses.get(st[0]) if state_poses else null
		if p and not p.changed.is_connected(_on_pose_changed):
			p.changed.connect(_on_pose_changed)
		for f in FINGERS.size():
			var k := 5 * s + f
			var d: String = FINGERS[f]
			var on: bool = p != null and not f in st[2] and bool(p.get(d + "_enabled")) \
				and (st[0] != "thumb_up" or thumb_up_pose != null)
			_state_on[k] = on
			if not on:
				continue
			_state_fingers[f] = true
			if f == 0:
				_state_values[k] = Vector4(p.thumb_spread, p.thumb_metacarpal_curl,
					p.thumb_proximal_curl, p.thumb_distal_curl)
				_state_twists[k] = p.thumb_metacarpal_twist
			else:
				_state_values[k] = Vector4(p.get(d + "_spread"), p.get(d + "_proximal_curl"),
					p.get(d + "_intermediate_curl"), p.get(d + "_distal_curl"))
				_state_twists[k] = 0.0
			var inputs := PackedInt32Array(st[3])
			for i: int in FINGER_INPUTS[f]:
				if not i in inputs:
					inputs.append(i)
			_state_inputs[k] = inputs


# The closures dictionary of pose_fingers() into _preview.
func _preview_from(closures: Dictionary) -> void:
	for f in FINGERS.size():
		_preview[f] = closures.get(FINGERS[f], 0.0)
	_preview[5] = closures.get("thumb_up", 0.0)
	var inputs: Array = closures.get("inputs", [])
	for i in 5:
		_preview[6 + i] = inputs[i] if i < inputs.size() else 0.0


func _on_pose_changed() -> void:
	_poses_dirty = true


# Poses finger [param f] (bones [param bones]) with the closures [param c] (as _closure) and
# holding at [param held] (_blend()). The thumb's twist of the result is kept for
# get_thumb_twist().
func _pose_finger(skel: Skeleton3D, side: int, bones: Array[int], f: int, c: Array[float],
		held: float) -> void:
	var v := _blend(f, c, held)
	if f == 0:
		_twist = _blend_twist
	_apply(skel, side, bones, f == 0, v, _blend_twist)


# Values of finger [param f] for the closures [param c] (as _closure) and holding at
# [param held]: from relaxed to controller up to ON_CONTROLLER and from controller to closed
# after that, then towards the thumb up, the states of state_poses and the grab. Returns the
# spread and curls; the twist is left in _blend_twist (nothing is allocated per frame).
func _blend(f: int, closures: Array[float], held: float) -> Vector4:
	var c := closures[f]
	var up := closures[5]
	var a := f if c <= ON_CONTROLLER else 5 + f
	var t := c / ON_CONTROLLER if c <= ON_CONTROLLER \
		else (c - ON_CONTROLLER) / (1.0 - ON_CONTROLLER)
	var v := _pose_values[a].lerp(_pose_values[a + 5], t)
	var twist := lerpf(_pose_twists[a], _pose_twists[a + 5], t)
	if f == 0 and up > 0.0 and thumb_up_pose:
		v = v.lerp(_pose_values[20], up)
		twist = lerpf(twist, _pose_twists[20], up)
	if _state_fingers[f]:
		var total := 0.0
		var sum := Vector4()
		var sum_twist := 0.0
		for s in STATES.size():
			var k := 5 * s + f
			if not _state_on[k]:
				continue
			var w := _state_weight(s, _state_inputs[k], closures)
			if w <= 0.0:
				continue
			total += w
			sum += _state_values[k] * w
			sum_twist += _state_twists[k] * w
		if total > 0.0:
			# Below 1 the rest is the finger's own blend; above, an average of the states.
			var keep := maxf(1.0 - total, 0.0)
			var n := maxf(total, 1.0)
			v = v * keep + sum / n
			twist = twist * keep + sum_twist / n
	v = v.lerp(_pose_values[15 + f], held)
	_blend_twist = lerpf(twist, _pose_twists[15 + f], held)
	return v


# Weight of state [param s] of STATES for the inputs [param inputs] (indices in its inputs) of
# [param closures] (as _closure: the inputs from index 6): 1 at the state's values, down to 0
# INPUT_REACH away from them in any of those inputs.
static func _state_weight(s: int, inputs: PackedInt32Array, closures: Array[float]) -> float:
	var at: Array = STATES[s][1]
	var w := 1.0
	for i in inputs:
		w *= maxf(0.0, 1.0 - absf(closures[6 + i] - float(at[i])) / INPUT_REACH[i])
	return w


## Like [GXDKFingerPosesModifier3D]: from rest, turns about X (curl) and the spread about X
## (thumb) or Z (the rest), with each hand's sign, and the thumb's metacarpal about its own -Y
## (twist: positive turns its pad towards the fingers).
static func _apply(skel: Skeleton3D, hand_side: int, bones: Array[int], thumb: bool, v: Vector4,
		twist: float) -> void:
	var side := 1.0 if hand_side == 1 else -1.0
	for k in bones.size():
		var i := bones[k]
		if i < 0:
			continue
		var b := skel.get_bone_rest(i).basis
		if k == 0:
			if thumb:
				b = b.rotated(Vector3(1.0, 0.0, 0.0), v.x)
				b = b.rotated(Vector3(0.0, 0.0, 1.0), v.y * side)
				b = b * Basis(Vector3(0.0, -1.0, 0.0), twist * side)
			else:
				b = b.rotated(Vector3(0.0, 0.0, 1.0), v.x * side)
				b = b.rotated(Vector3(1.0, 0.0, 0.0), v.y)
		else:
			b = b.rotated(Vector3(1.0, 0.0, 0.0), v[k + 1])
		skel.set_bone_pose_rotation(i, b.get_rotation_quaternion())
#endregion
