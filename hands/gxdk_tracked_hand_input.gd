#-------------------------------------------------------------------------------
# gxdk_tracked_hand_input.gd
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
class_name GXDKTrackedHandInput
extends Node3D

## Turns a tracked hand into input: the pinch presses actions and the hand gets an aim ray.
##
## A child of a [GXDKCollisionHand]. While that hand is tracked by hand tracking (its
## [XRHandTracker] has data and does not come from a controller) it measures the distance between
## the thumb tip and the index tip:[br]
## - below [member pinch_distance] the hand [b]pinches[/b] and stops pinching above
##   [member release_distance] (the gap between both keeps it from flickering). While it pinches,
##   the hand reports [member pinch_actions] at 1.0 and [member pinch_button_actions] pressed
##   ([method GXDKCollisionHand.set_virtual_input]), so [GXDKPickup] grabs (its
##   [code]grip[/code]), [GXDKPointer] presses (its [code]trigger[/code]) and anything that reads
##   the hand's input sees the pinch like a controller press. While the hand holds something, the
##   actions in [member skip_while_holding] are not pressed, so pinching to hold a tool does not
##   also fire its [GXDKHeldAction].[br]
## - the hand gets an [b]aim ray[/b] ([member GXDKCollisionHand.aim_transform]) from an
##   estimated shoulder through the pinch point, between the thumb and index knuckles, which stays
##   still while the fingers pinch. [GXDKPointer] and [GXDKTeleport] follow it instead of their
##   bone. With [member aim_pose_action] the runtime's pose of the controller tracker is used when
##   it has tracking data.[br][br]
## With controllers it does nothing. Use [GXDKHandFocus] so that one pinch does not grab and press
## at once: the pinch reaches the function that has the focus. [GXDKHandPoseSignals] detects the
## hand's poses (fist, point, thumbs up...).[br][br]
## It is a [Node3D] only because [method GXDKPickup.get_pickup] walks the hand's children as such;
## its transform is not used.[br][br]
## The joints of an [XRHandTracker] come in real metres; like
## [method XRPose.get_adjusted_transform], their positions are multiplied by
## [member XROrigin3D.world_scale] before they are placed in the world (the aim ray and
## [method get_joint_position]). The pinch distances stay in real metres.

## Emitted when the hand starts pinching.
signal pinched
## Emitted when the hand stops pinching (also when hand tracking is lost).
signal pinch_released
## Emitted when hand tracking starts or stops driving this hand.
signal tracking_changed(active: bool)

#region Export variables
## Off, the hand gets no input or aim ray from here.
@export var enabled: bool = true:
	set(value):
		enabled = value
		if not enabled and is_inside_tree() and not Engine.is_editor_hint():
			_set_active(false)

@export_group("Pinch")

## Distance between the thumb and index tips below which the hand pinches (m).
@export_range(0.005, 0.1, 0.001, "suffix:m") var pinch_distance: float = 0.02

## Distance between the thumb and index tips above which the pinch is released (m). Keep it above
## [member pinch_distance].
@export_range(0.005, 0.15, 0.001, "suffix:m") var release_distance: float = 0.035

## Distance between the tips of an open pinch: [method get_pinch_strength] is 0 from here (m).
@export_range(0.02, 0.2, 0.001, "suffix:m") var open_distance: float = 0.08

## Float actions the hand reports at 1.0 while it pinches.
@export var pinch_actions: Array[String] = ["grip", "trigger"]

## Button actions the hand reports pressed while it pinches.
@export var pinch_button_actions: Array[String] = ["grip_click", "trigger_click"]

## Actions of the pinch that are not pressed while the hand's [GXDKPickup] holds something.
@export var skip_while_holding: Array[String] = ["trigger", "trigger_click"]

@export_group("Aim")

## Gives the hand an aim ray.
@export var aim_enabled: bool = true:
	set(value):
		aim_enabled = value
		if not aim_enabled and _hand and not Engine.is_editor_hint():
			_hand.aim_transform = null

## A pose of the hand's controller tracker used as the aim ray while it has tracking data (for
## example [code]aim[/code] when the action map binds the runtime's hand aim). Empty, or without
## data, the ray is computed from the joints.
@export var aim_pose_action: String = ""

## Shoulder from the head, for the computed ray: X towards the hand's side, Y up, Z back (m).
@export var shoulder_offset: Vector3 = Vector3(0.17, -0.2, 0.05)

## Seconds the aim ray takes to follow the hand (about two thirds of the way); 0 does not smooth.
@export_range(0.0, 0.5, 0.01, "suffix:s") var aim_smoothing: float = 0.05
#endregion

#region Private variables
var _hand: GXDKCollisionHand
var _pickup: GXDKPickup
var _active: bool = false
var _pinching: bool = false
var _tip_distance: float = INF
var _aim := Transform3D()
var _has_aim: bool = false
# Actions this node pressed on the hand.
var _pressed: Dictionary = {}
#endregion


#region Public functions
## True while hand tracking drives this hand.
func is_active() -> bool:
	return _active


## True while the hand pinches.
func is_pinching() -> bool:
	return _pinching


## Distance between the thumb and index tips (m), or [constant INF] without hand tracking.
func get_tip_distance() -> float:
	return _tip_distance


## How closed the pinch is: 0 at [member open_distance] or more, 1 at [member pinch_distance] or
## less.
func get_pinch_strength() -> float:
	if not _active:
		return 0.0
	return clampf(inverse_lerp(open_distance, pinch_distance, _tip_distance), 0.0, 1.0)


## Aim ray in the world (-Z forward), valid while [method has_aim] is true.
func get_aim_transform() -> Transform3D:
	return _space() * _aim


## True while the hand has an aim ray from this node.
func has_aim() -> bool:
	return _has_aim


## The hand's [XRHandTracker] while it drives the hand, or null.
func get_hand_tracker() -> XRHandTracker:
	if not _hand:
		return null
	var tracker := _hand.get_hand_tracker()
	if tracker and tracker.hand_tracking_source == XRHandTracker.HAND_TRACKING_SOURCE_CONTROLLER:
		return null
	return tracker


## World position of a joint of the hand's [XRHandTracker] ([enum XRHandTracker.HandJoint]).
func get_joint_position(joint: XRHandTracker.HandJoint) -> Vector3:
	var tracker := get_hand_tracker()
	if not tracker:
		return Vector3()
	return _space() * _joint_origin(tracker, joint)
#endregion


#region Private functions
func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if not get_parent() is GXDKCollisionHand:
		warnings.push_back("This node must be a child of a GXDKCollisionHand.")
	if release_distance <= pinch_distance:
		warnings.push_back("release_distance must be larger than pinch_distance.")
	return warnings


func _enter_tree() -> void:
	_hand = get_parent() as GXDKCollisionHand
	# Before the hand's functions read its input.
	process_priority = -10


func _exit_tree() -> void:
	if not Engine.is_editor_hint():
		_set_active(false)
	_hand = null
	_pickup = null


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or not _hand:
		return
	var tracker := get_hand_tracker() if enabled else null
	_set_active(tracker != null)
	if not tracker:
		return
	var thumb := tracker.get_hand_joint_transform(XRHandTracker.HAND_JOINT_THUMB_TIP).origin
	var index := tracker.get_hand_joint_transform(XRHandTracker.HAND_JOINT_INDEX_FINGER_TIP).origin
	_tip_distance = thumb.distance_to(index)
	if _pinching:
		_pinching = _tip_distance < release_distance
		if not _pinching:
			pinch_released.emit()
	elif _tip_distance < pinch_distance:
		_pinching = true
		pinched.emit()
	_update_actions()
	if aim_enabled:
		_update_aim(tracker, delta)


func _set_active(active: bool) -> void:
	if active == _active:
		return
	_active = active
	if not active:
		_tip_distance = INF
		if _pinching:
			_pinching = false
			pinch_released.emit()
		_update_actions()
		_has_aim = false
		if _hand:
			_hand.aim_transform = null
	tracking_changed.emit(active)


func _update_actions() -> void:
	var holding := _is_holding()
	# Both lists in turn, without joining them into a new Array every frame.
	for action in pinch_actions:
		_update_action(action, holding)
	for action in pinch_button_actions:
		_update_action(action, holding)


func _update_action(action: String, holding: bool) -> void:
	var on := _pinching and not (holding and skip_while_holding.has(action))
	if on == _pressed.has(action):
		return
	if on:
		_pressed[action] = true
		_hand.set_virtual_input(action, true if pinch_button_actions.has(action) else 1.0)
	else:
		_pressed.erase(action)
		_hand.set_virtual_input(action, null)


func _is_holding() -> bool:
	if not is_instance_valid(_pickup):
		_pickup = GXDKPickup.get_pickup(_hand)
	return _pickup != null and _pickup.has_picked_up()


# Aim ray in the tracking space: from the shoulder through the pinch point.
func _update_aim(tracker: XRHandTracker, delta: float) -> void:
	var target := Transform3D()
	var found := false
	if aim_pose_action != "":
		var controller := XRServer.get_tracker(
			&"left_hand" if _hand.hand == 0 else &"right_hand") as XRControllerTracker
		var pose := controller.get_pose(aim_pose_action) if controller else null
		if pose and pose.has_tracking_data:
			target = pose.get_adjusted_transform()
			found = true
	if not found:
		var thumb := _joint_origin(tracker, XRHandTracker.HAND_JOINT_THUMB_PHALANX_PROXIMAL)
		var index := _joint_origin(tracker, XRHandTracker.HAND_JOINT_INDEX_FINGER_PHALANX_PROXIMAL)
		var origin := (thumb + index) * 0.5
		var direction := origin - _shoulder(tracker, origin)
		if direction.length() < 0.01:
			return
		direction = direction.normalized()
		var up := Vector3.UP if absf(direction.y) < 0.99 else Vector3.BACK
		target = Transform3D(Basis.looking_at(direction, up), origin)
	if _has_aim and aim_smoothing > 0.0:
		var weight := 1.0 - exp(-delta / aim_smoothing)
		target = _aim.interpolate_with(target, weight)
	_aim = target.orthonormalized()
	_has_aim = true
	var tracked := _hand.get_tracked_transform(false)
	_hand.aim_transform = tracked.affine_inverse() * _aim


# Estimated shoulder in the tracking space (with the world scale), from the head (or the wrist
# without a head).
func _shoulder(tracker: XRHandTracker, pinch_point: Vector3) -> Vector3:
	var side := -1.0 if _hand.hand == 0 else 1.0
	var head := XRServer.get_tracker(&"head") as XRPositionalTracker
	var pose := head.get_pose(&"default") if head else null
	var scale := XRServer.world_scale
	if not pose or not pose.has_tracking_data:
		var wrist := _joint_origin(tracker, XRHandTracker.HAND_JOINT_WRIST)
		return wrist - (pinch_point - wrist).normalized() * 0.4 * scale
	var head_transform := pose.get_adjusted_transform()
	var forward := -head_transform.basis.z
	forward.y = 0.0
	var yaw := Basis()
	if forward.length() > 0.01:
		yaw = Basis.looking_at(forward.normalized(), Vector3.UP)
	return head_transform.origin + yaw * Vector3(shoulder_offset.x * side, shoulder_offset.y,
		shoulder_offset.z) * scale


# Position of a joint in the tracking space, with the world scale (the joints come in real metres,
# the poses of the trackers with it).
func _joint_origin(tracker: XRHandTracker, joint: XRHandTracker.HandJoint) -> Vector3:
	return tracker.get_hand_joint_transform(joint).origin * XRServer.world_scale


# Tracking space in the world: the hand's parent (the XROrigin3D).
func _space() -> Transform3D:
	var parent := _hand.get_parent() as Node3D if _hand else null
	return parent.global_transform if parent else Transform3D()
#endregion
