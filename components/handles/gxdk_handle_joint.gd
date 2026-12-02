#-------------------------------------------------------------------------------
# gxdk_handle_joint.gd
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
class_name GXDKHandleJoint
extends Node3D

## Articulated piece moved by pulling a handle: a door, a drawer, a lever or a turning knob.
##
## It goes on the piece's axis (a door's hinge, the front of a closed drawer, the axis of a lever
## or knob) and the piece hangs from it: its mesh, its collision and one or more [GXDKHandle]s,
## which are what the hand grabs. While a hand holds a handle, this node follows the controller
## within its limits:[br]
## - [constant HINGE]: turns around [member axis] following the hand's position (doors, lids,
##   levers).[br]
## - [constant SLIDER]: slides along [member axis] following the hand's position (drawers,
##   sliders).[br]
## - [constant TWIST]: turns around [member axis] following the wrist's turn (knobs, taps,
##   valves, dials).[br][br]
## The movement is kinematic: the piece has no physics of its own, so it does not push or throw
## the player, and [GXDKHandle] keeps GXDK from treating the handle as a handhold to climb. If the
## piece has collision, make it an [AnimatableBody3D] (or a [StaticBody3D]) inside this node:
## while it is dragged it does not collide with the hand that moves it nor, with
## [member ignore_player_while_held], with the player's body.[br][br]
## [member value] is the piece's position relative to how the node is placed with
## [code]value = 0[/code]: degrees in [constant HINGE] and [constant TWIST], metres in
## [constant SLIDER]. It can be changed in the editor to see the piece open.

## Emitted when [member value] changes.
signal value_changed(value: float)
## Emitted when a limit is reached: [param is_max] is true at [member max_value].
signal limit_reached(is_max: bool)
## Emitted when a hand starts moving the piece with [param handle].
signal grabbed(handle: GXDKHandle, pickup: GXDKPickup)
## Emitted when the last hand releases the piece.
signal released(handle: GXDKHandle, pickup: GXDKPickup)

## How the piece moves.
enum Motion {
	## Turns around [member axis] following the hand's position.
	HINGE,
	## Slides along [member axis] following the hand's position.
	SLIDER,
	## Turns around [member axis] following the wrist's turn.
	TWIST,
}

## Minimum distance (m) from the hand to the axis to measure its angle in [constant HINGE]: closer,
## the angle is not reliable and the piece does not move.
const MIN_HINGE_RADIUS := 0.02

#region Export variables
## How the piece moves.
@export var motion: Motion = Motion.HINGE:
	set(new_value):
		var rest := _get_rest()
		motion = new_value
		_apply(rest)
		update_configuration_warnings()

## Turn or slide axis, in this node's local space. In [constant HINGE] and [constant TWIST], the
## angle grows turning counter-clockwise around the axis (right-hand rule); in [constant SLIDER],
## the distance grows towards where it points.
@export var axis: Vector3 = Vector3.UP:
	set(new_value):
		var rest := _get_rest()
		axis = new_value
		_apply(rest)
		update_configuration_warnings()

## Lower limit of [member value] (degrees or metres).
@export var min_value: float = 0.0:
	set(new_value):
		min_value = new_value
		update_configuration_warnings()

## Upper limit of [member value] (degrees or metres).
@export var max_value: float = 90.0:
	set(new_value):
		max_value = new_value
		update_configuration_warnings()

## Current position (degrees or metres), between [member min_value] and [member max_value].
@export var value: float = 0.0:
	set(new_value):
		var rest := _get_rest()
		var old := value
		value = clampf(new_value, min_value, max_value) if min_value <= max_value else new_value
		_apply(rest)
		if not is_inside_tree() or Engine.is_editor_hint():
			_update_limit_flags()
			return
		if not is_equal_approx(old, value):
			value_changed.emit(value)
		# On every assignment, even below is_equal_approx(): an eased tween or a clamped drag can
		# reach the limit in steps too small to count as a change.
		_check_limits()

## If true, the piece does not move when its handles are pulled (a locked door). The handles can
## still be grabbed, but they do not make the player climb unless
## [member GXDKHandle.climb_when_locked].
@export var locked: bool = false

## Position the piece returns to when released, at [member return_speed].
@export var return_value: float = 0.0

## Speed (degrees or metres per second) at which it returns to [member return_value] when nobody
## holds it. 0 = it stays where it is released. For spring levers or self-closing doors.
@export_range(0.0, 1000.0, 0.01, "or_greater") var return_speed: float = 0.0:
	set(new_value):
		return_speed = new_value
		_update_processing()

## If true, while a hand holds the piece, its collision bodies do not collide with the player's
## body (as GXDK does with what is grabbed): a door that opens towards the player does not push
## them. GXDK removes the exception once they stop touching, not before.
@export var ignore_player_while_held: bool = true
#endregion


#region Private variables
# The node's transform with value = 0, in the parent's space (in game; in the editor it is
# computed).
var _rest: Transform3D
var _has_rest: bool = false
# Hands holding the piece: { handle, pickup, bodies (added exceptions) }. The first one moves it.
var _holders: Array[Dictionary] = []
# Exceptions of the piece's bodies with the player, while someone holds it.
var _player_pairs: Array = []
# Drag reference of the active hand.
var _drag_start_value: float = 0.0
var _drag_reference: Vector3
var _drag_angle: float = 0.0
var _drag_twist_axis: int = 0
var _tween: Tween
# Whether value is at max_value / min_value: limit_reached is emitted when one turns on.
var _at_max: bool = false
var _at_min: bool = false
#endregion


#region Public functions
## true if a hand holds the piece.
func is_held() -> bool:
	return not _holders.is_empty()


## Position between the limits, from 0 ([member min_value]) to 1 ([member max_value]).
func get_ratio() -> float:
	if is_equal_approx(min_value, max_value):
		return 0.0
	return clampf((value - min_value) / (max_value - min_value), 0.0, 1.0)


## Takes the piece to [param target] (degrees or metres) in [param duration] seconds, for example
## to open or close with a button. It does nothing while a hand holds it.
func move_to(target: float, duration: float = 0.3) -> void:
	if is_held():
		return
	_kill_tween()
	if duration <= 0.0 or not is_inside_tree():
		value = target
		return
	# On physics frames, like a drag, so the piece's bodies move in step with the physics.
	_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT) \
			.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_tween.tween_property(self, "value", clampf(target, min_value, max_value), duration)


## Starts moving the piece with the hand of [param pickup] on [param handle]. Called by
## [GXDKHandle] when it is grabbed.
func begin_drag(handle: GXDKHandle, pickup: GXDKPickup) -> void:
	for h in _holders:
		if h["pickup"] == pickup:
			return
	var holder := {"handle": handle, "pickup": pickup, "bodies": []}
	_add_exceptions(holder)
	_holders.append(holder)
	if _holders.size() == 1:
		_kill_tween()
		_start_reference(pickup)
		_update_processing()
		grabbed.emit(handle, pickup)


## Moves the piece with the controller of [param pickup] at [param controller_target] (global).
## Called by [GXDKHandle] every physics frame while it is held; only the first hand counts.
func drag(pickup: GXDKPickup, controller_target: Transform3D) -> void:
	if _holders.is_empty() or _holders[0]["pickup"] != pickup:
		return
	if locked:
		# If it is unlocked with the hand on the handle, the piece starts from where the hand is
		# then.
		_start_reference(pickup)
		return
	var parent_inv := _get_parent_transform().affine_inverse()
	var a := _axis_in_parent()
	if a == Vector3.ZERO:
		return
	var target := value
	match motion:
		Motion.SLIDER:
			var p := parent_inv * controller_target.origin
			target = _drag_start_value + (p - _drag_reference).dot(a)
		_:
			var v := _drag_vector(parent_inv, controller_target, a)
			if v == Vector3.ZERO:
				return
			_drag_angle += atan2(_drag_reference.cross(v).dot(a), _drag_reference.dot(v))
			_drag_reference = v
			target = _drag_start_value + rad_to_deg(_drag_angle)
	var clamped := clampf(target, min_value, max_value)
	value = clamped
	if not is_equal_approx(clamped, target):
		# Against a limit, the reference stays with the hand: when coming back, the piece follows
		# it at once, without having to undo what the hand overshot.
		_start_reference(pickup)


## Stops moving the piece with [param pickup]. Called by [GXDKHandle] when it is released. If
## another hand still holds it, that one takes over.
func end_drag(pickup: GXDKPickup) -> void:
	for i in _holders.size():
		var holder: Dictionary = _holders[i]
		if holder["pickup"] != pickup:
			continue
		_remove_pairs(holder["bodies"])
		_holders.remove_at(i)
		if i == 0 and not _holders.is_empty():
			_start_reference(_holders[0]["pickup"])
		elif _holders.is_empty():
			_remove_pairs(_player_pairs)
			_update_processing()
			released.emit(holder["handle"], pickup)
		return
#endregion


#region Private functions
func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if axis.is_zero_approx():
		warnings.append("The axis can't be zero.")
	if min_value > max_value:
		warnings.append("min_value is greater than max_value.")
	if find_children("*", "GXDKHandle", true, false).is_empty():
		warnings.append("Add a GXDKHandle as a descendant so the player can move this part.")
	return warnings


func _ready() -> void:
	_update_limit_flags()
	_rest = _get_rest()
	_has_rest = not Engine.is_editor_hint()
	_update_processing()


func _exit_tree() -> void:
	for holder in _holders:
		_remove_pairs(holder["bodies"])
	_remove_pairs(_player_pairs)
	_holders.clear()


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or is_held() or return_speed <= 0.0:
		return
	if (_tween and _tween.is_valid()) or is_equal_approx(value, return_value):
		return
	value = move_toward(value, return_value, return_speed * delta)


func _update_processing() -> void:
	set_physics_process(not Engine.is_editor_hint() and return_speed > 0.0)


func _kill_tween() -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = null


# Offset of the piece for a given position, in its rest space.
func _offset(motion_value: float) -> Transform3D:
	var a := axis.normalized()
	if a == Vector3.ZERO:
		return Transform3D()
	if motion == Motion.SLIDER:
		return Transform3D(Basis(), a * motion_value)
	return Transform3D(Basis(a, deg_to_rad(motion_value)), Vector3.ZERO)


# Rest transform (value = 0) in the parent's space.
func _get_rest() -> Transform3D:
	if _has_rest:
		return _rest
	return transform * _offset(value).affine_inverse()


# Moves the node to value from its rest. Outside the tree it does nothing: when the scene loads,
# the saved transform already carries value, and the setters are called after setting it.
func _apply(rest: Transform3D) -> void:
	if is_inside_tree():
		transform = rest * _offset(value)


func _get_parent_transform() -> Transform3D:
	var parent := get_parent_node_3d()
	return parent.global_transform if parent else Transform3D()


# Axis in the parent's space (unit), or zero.
func _axis_in_parent() -> Vector3:
	return (_get_rest().basis * axis).normalized()


# Vector whose turn around the axis is measured: from the hinge to the hand in HINGE, an axis of
# the controller in TWIST. In the parent's space, perpendicular to the axis and unit; zero if
# it is no good.
func _drag_vector(parent_inv: Transform3D, controller_target: Transform3D, a: Vector3) -> Vector3:
	var v: Vector3
	if motion == Motion.TWIST:
		v = (parent_inv.basis * controller_target.basis)[_drag_twist_axis]
	else:
		v = parent_inv * controller_target.origin - _get_rest().origin
	v -= a * v.dot(a)
	var min_length := MIN_HINGE_RADIUS if motion == Motion.HINGE else 0.1
	if v.length() < min_length:
		return Vector3.ZERO
	return v.normalized()


func _start_reference(pickup: GXDKPickup) -> void:
	var controller_target := pickup.get_controller_target()
	var parent_inv := _get_parent_transform().affine_inverse()
	var a := _axis_in_parent()
	_drag_start_value = value
	_drag_angle = 0.0
	if motion == Motion.SLIDER:
		_drag_reference = parent_inv * controller_target.origin
		return
	if motion == Motion.TWIST:
		# The controller axis most perpendicular to the turn axis: the one that best shows the
		# wrist's turn.
		var b := parent_inv.basis * controller_target.basis
		_drag_twist_axis = 0
		for i in 3:
			if absf(b[i].normalized().dot(a)) < absf(b[_drag_twist_axis].normalized().dot(a)):
				_drag_twist_axis = i
	_drag_reference = _drag_vector(parent_inv, controller_target, a)
	if _drag_reference == Vector3.ZERO:
		# The hand is on the axis: it is measured from any perpendicular.
		_drag_reference = a.cross(Vector3.UP if absf(a.y) < 0.9 else Vector3.RIGHT).normalized()


func _check_limits() -> void:
	var was_max := _at_max
	var was_min := _at_min
	_update_limit_flags()
	if _at_max and not was_max:
		limit_reached.emit(true)
	elif _at_min and not was_min:
		limit_reached.emit(false)


func _update_limit_flags() -> void:
	_at_max = is_equal_approx(value, max_value)
	_at_min = is_equal_approx(value, min_value)


# Bodies of the piece (without the handles): they do not collide with the hand that moves it or the
# player.
func _add_exceptions(holder: Dictionary) -> void:
	var pickup: GXDKPickup = holder["pickup"]
	var hand := pickup.get_xr_collision_hand()
	if hand:
		_add_pairs(hand, holder["bodies"])
	if ignore_player_while_held and _player_pairs.is_empty():
		var player := GXDKHandle.get_player_body(pickup)
		if player:
			_add_pairs(player, _player_pairs)


func _add_pairs(other: PhysicsBody3D, pairs: Array) -> void:
	for body in find_children("*", "PhysicsBody3D", true, false):
		if body is GXDKHandle or body == other:
			continue
		GXDK.add_collision_exception(other, body)
		pairs.append([other, body])


func _remove_pairs(pairs: Array) -> void:
	for pair in pairs:
		if is_instance_valid(pair[0]) and is_instance_valid(pair[1]):
			GXDK.remove_collision_exception(pair[0], pair[1])
	pairs.clear()
#endregion
