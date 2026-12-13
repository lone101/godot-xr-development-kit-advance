#-------------------------------------------------------------------------------
# gxdk_hand_pose_signals.gd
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
class_name GXDKHandPoseSignals
extends Node3D

## Detects the poses of a tracked hand and emits signals.
##
## A child of a [GXDKCollisionHand]. While that hand is tracked by hand tracking (its
## [XRHandTracker] has data and does not come from a controller) it measures how curled each finger
## is ([method get_finger_curl], 0 straight, 1 closed), where the palm and the thumb point, and
## compares them with each [GXDKHandShape] in [member poses]. A pose starts when the hand holds it
## for its [member GXDKHandShape.hold_time] ([signal pose_started]) and ends when the hand leaves it
## for its [member GXDKHandShape.release_time] or tracking is lost ([signal pose_ended]). Several
## poses can be active at once (an open palm towards the head is both). A pose with an
## [member GXDKHandShape.action] makes the hand report that action pressed while it lasts.[br][br]
## Each finger's curl adds the bends of its joints, from the knuckle to the tip, over
## [constant FULL_BEND]; the thumb's comes from how close its tip is to the index and middle
## fingers, relative to the size of the hand. With controllers it does nothing.[br][br]
## It is a [Node3D] only because [method GXDKPickup.get_pickup] walks the hand's children as such;
## its transform is not used.

## Emitted when the hand starts a pose.
signal pose_started(pose_name: StringName)
## Emitted when the hand ends a pose (also when hand tracking is lost).
signal pose_ended(pose_name: StringName)

## The fingers, for [method get_finger_curl].
enum Finger {
	THUMB, ## The thumb.
	INDEX, ## The index finger.
	MIDDLE, ## The middle finger.
	RING, ## The ring finger.
	LITTLE, ## The little finger.
}

## Sum of the bends of a finger's joints that counts as fully curled.
const FULL_BEND := PI
## Thumb tip to the index or middle finger, over the hand's size, of a straight thumb (curl 0).
const THUMB_OPEN := 0.7
## Thumb tip to the index or middle finger, over the hand's size, of a closed thumb (curl 1).
const THUMB_CLOSED := 0.25
## The kit's poses, used while [member poses] is empty.
const DEFAULT_POSES: Array[String] = [
	"res://addons/gxdk_advance/hands/shapes/gxdk_open_palm.tres",
	"res://addons/gxdk_advance/hands/shapes/gxdk_fist.tres",
	"res://addons/gxdk_advance/hands/shapes/gxdk_point.tres",
	"res://addons/gxdk_advance/hands/shapes/gxdk_thumbs_up.tres",
	"res://addons/gxdk_advance/hands/shapes/gxdk_palm_to_head.tres",
]

#region Export variables
## Off, no pose is detected (the active ones end).
@export var enabled: bool = true:
	set(value):
		enabled = value
		if not enabled and is_inside_tree() and not Engine.is_editor_hint():
			_end_all()

## The poses to detect. Empty, the kit's five ([constant DEFAULT_POSES]).
@export var poses: Array[GXDKHandShape] = []

## A finger whose curl is below this counts as extended.
@export_range(0.0, 1.0, 0.01) var extended_below: float = 0.35

## A finger whose curl is above this counts as curled.
@export_range(0.0, 1.0, 0.01) var curled_above: float = 0.55
#endregion

#region Private variables
var _hand: GXDKCollisionHand
var _active: bool = false
var _curls := PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])
var _palm := Vector3()
var _thumb := Vector3()
var _palm_center := Vector3()
# The joints of this frame in the tracking space, kept so no array is made per frame.
var _joints := PackedVector3Array()
# GXDKHandShape -> seconds matching (before it starts) or not matching (while active).
var _timers: Dictionary = {}
# The active GXDKHandShapes.
var _started: Array[GXDKHandShape] = []
var _defaults: Array[GXDKHandShape] = []
#endregion


#region Public functions
## True while hand tracking drives this hand.
func is_active() -> bool:
	return _active


## The poses detected now, by [member GXDKHandShape.pose_name].
func get_active_poses() -> Array[StringName]:
	var names: Array[StringName] = []
	for shape in _started:
		names.push_back(shape.pose_name)
	return names


## True while the pose named [param pose_name] is active.
func is_pose_active(pose_name: StringName) -> bool:
	for shape in _started:
		if shape.pose_name == pose_name:
			return true
	return false


## How curled [param finger] is ([enum Finger]): 0 straight, 1 closed.
func get_finger_curl(finger: Finger) -> float:
	return _curls[finger]


## What [param finger] does now: extended, curled or in between ([code]ANY[/code]).
func get_finger_state(finger: Finger) -> GXDKHandShape.FingerState:
	var curl := _curls[finger]
	if curl < extended_below:
		return GXDKHandShape.FingerState.EXTENDED
	if curl > curled_above:
		return GXDKHandShape.FingerState.CURLED
	return GXDKHandShape.FingerState.ANY


## Direction the palm faces, in the world (zero without hand tracking).
func get_palm_normal() -> Vector3:
	return _palm


## Direction the thumb points, from its first joint to its tip, in the world.
func get_thumb_direction() -> Vector3:
	return _thumb


## True if the hand matches [param shape] now (without its hold and release times).
func matches(shape: GXDKHandShape) -> bool:
	if not _active or not shape:
		return false
	for finger in 5:
		var wanted := shape.get_finger_state(finger)
		if wanted != GXDKHandShape.FingerState.ANY and get_finger_state(finger as Finger) != wanted:
			return false
	return _points(_palm, shape.palm, shape.max_angle) \
		and _points(_thumb, shape.thumb_direction, shape.max_angle)
#endregion


#region Private functions
func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if not get_parent() is GXDKCollisionHand:
		warnings.push_back("This node must be a child of a GXDKCollisionHand.")
	if extended_below >= curled_above:
		warnings.push_back("extended_below must be smaller than curled_above.")
	return warnings


func _enter_tree() -> void:
	_hand = get_parent() as GXDKCollisionHand


func _exit_tree() -> void:
	if not Engine.is_editor_hint():
		_end_all()
	_hand = null


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or not _hand:
		return
	var tracker := _hand.get_hand_tracker() if enabled else null
	if tracker and tracker.hand_tracking_source == XRHandTracker.HAND_TRACKING_SOURCE_CONTROLLER:
		tracker = null
	if not tracker:
		_end_all()
		return
	_active = true
	_measure(tracker)
	for shape in _get_poses():
		var on := matches(shape)
		var active := _started.has(shape)
		if on == active:
			_timers[shape] = 0.0
			continue
		var time: float = _timers.get(shape, 0.0) + delta
		_timers[shape] = time
		if on and time >= shape.hold_time:
			_start(shape)
		elif not on and time >= shape.release_time:
			_end(shape)


func _get_poses() -> Array[GXDKHandShape]:
	if not poses.is_empty():
		return poses
	if _defaults.is_empty():
		for path in DEFAULT_POSES:
			var shape := load(path) as GXDKHandShape
			if shape:
				_defaults.push_back(shape)
	return _defaults


func _start(shape: GXDKHandShape) -> void:
	_started.push_back(shape)
	_timers[shape] = 0.0
	if shape.action != "":
		_hand.set_virtual_input(shape.action, true)
	pose_started.emit(shape.pose_name)


func _end(shape: GXDKHandShape) -> void:
	_started.erase(shape)
	_timers[shape] = 0.0
	if shape.action != "" and _hand:
		_hand.set_virtual_input(shape.action, null)
	pose_ended.emit(shape.pose_name)


func _end_all() -> void:
	_active = false
	_palm = Vector3()
	_thumb = Vector3()
	_curls.fill(0.0)
	_timers.clear()
	for shape in _started.duplicate():
		_end(shape)


# Curls, palm and thumb from the joints.
func _measure(tracker: XRHandTracker) -> void:
	var space := _space()
	if _joints.size() != XRHandTracker.HAND_JOINT_MAX:
		_joints.resize(XRHandTracker.HAND_JOINT_MAX)
	# Written in the member itself: a local copy would be copied on its first write.
	for j in XRHandTracker.HAND_JOINT_MAX:
		_joints[j] = space * tracker.get_hand_joint_transform(j).origin
	var p := _joints
	var wrist := p[XRHandTracker.HAND_JOINT_WRIST]
	var middle := p[XRHandTracker.HAND_JOINT_MIDDLE_FINGER_PHALANX_PROXIMAL]
	var size := maxf(wrist.distance_to(middle), 0.01)
	for finger in range(1, 5):
		var base: int = XRHandTracker.HAND_JOINT_INDEX_FINGER_METACARPAL + (finger - 1) * 5
		var bend := 0.0
		for k in 3:
			var a := p[base + k + 1] - p[base + k]
			var b := p[base + k + 2] - p[base + k + 1]
			if a.length() > 0.0001 and b.length() > 0.0001:
				bend += a.angle_to(b)
		_curls[finger] = clampf(bend / FULL_BEND, 0.0, 1.0)
	var tip := p[XRHandTracker.HAND_JOINT_THUMB_TIP]
	var near := minf(tip.distance_to(p[XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_INTERMEDIATE]),
		tip.distance_to(p[XRHandTracker.HAND_JOINT_MIDDLE_FINGER_PHALANX_INTERMEDIATE]))
	_curls[Finger.THUMB] = clampf(inverse_lerp(THUMB_OPEN, THUMB_CLOSED, near / size), 0.0, 1.0)
	var across := p[XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL] \
		- p[XRHandTracker.HAND_JOINT_PINKY_FINGER_PHALANX_PROXIMAL]
	_palm = across.cross(middle - wrist).normalized()
	if _hand.hand == 0:
		_palm = -_palm
	_palm_center = (wrist + middle) * 0.5
	_thumb = (tip - p[XRHandTracker.HAND_JOINT_THUMB_PHALANX_PROXIMAL]).normalized()


func _points(vector: Vector3, direction: GXDKHandShape.Direction, max_angle: float) -> bool:
	if direction == GXDKHandShape.Direction.ANY:
		return true
	if vector == Vector3.ZERO:
		return false
	var wanted := Vector3()
	match direction:
		GXDKHandShape.Direction.UP:
			wanted = _space().basis.y
		GXDKHandShape.Direction.DOWN:
			wanted = -_space().basis.y
		GXDKHandShape.Direction.TOWARD_HEAD, GXDKHandShape.Direction.AWAY_FROM_HEAD:
			wanted = _head_position() - _palm_center
			if direction == GXDKHandShape.Direction.AWAY_FROM_HEAD:
				wanted = -wanted
	if wanted.length() < 0.001:
		return false
	return vector.angle_to(wanted) <= max_angle


# The head in the world: the head tracker, or the current camera.
func _head_position() -> Vector3:
	var head := XRServer.get_tracker(&"head") as XRPositionalTracker
	var pose := head.get_pose(&"default") if head else null
	if pose and pose.has_tracking_data:
		return _space() * pose.get_adjusted_transform().origin
	var camera := get_viewport().get_camera_3d()
	return camera.global_position if camera else _palm_center


# Tracking space in the world: the hand's parent (the XROrigin3D).
func _space() -> Transform3D:
	var parent := _hand.get_parent() as Node3D if _hand else null
	return parent.global_transform if parent else Transform3D()
#endregion
