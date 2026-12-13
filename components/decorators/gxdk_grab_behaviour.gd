#-------------------------------------------------------------------------------
# gxdk_grab_behaviour.gd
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
class_name GXDKGrabBehaviour
extends GXDKRigidBodyBehaviour

## How a held [RigidBody3D] moves: axis locks, scaling with two hands and throw tuning.
##
## A child of the [RigidBody3D] (or [PhysicalBone3D]) in place of a [GXDKRigidBodyBehaviour]: it
## is one, so [member GXDKRigidBodyBehaviour.pivot_on_primary] and
## [member GXDKRigidBodyBehaviour.grab_as_static_body] still apply. It acts while a [GXDKPickup]
## holds the body, or a [GXDKLongReach] holds it at range; a body grabbed as static (the player
## moves) is not affected.[br][br]
## [b]Locks.[/b] [member lock_position] and [member lock_rotation] keep those axes as they were
## when the body was grabbed, measured in [member constraint_space]: the hand only drives the free
## ones (a tray that stays level, a piece that slides on a table, a dial that only turns).[br][br]
## [b]Two-hand scale.[/b] With [member two_hand_scale], holding the body with two hands and moving
## them apart or together scales it between [member min_scale] and [member max_scale]. The direct
## children of the body are scaled around its origin ([GXDKGrabPoint], [GXDKSnapPoint] and
## [Marker3D] children only move, so the hand is not scaled); the hands keep their grab offsets.
## [br][br]
## [b]Throw.[/b] When the last hand lets go, with [member tune_throw] the body leaves with the mean
## of its velocity over the last [member throw_smoothing_frames] physics frames it was held,
## times [member throw_velocity_scale] (and at most [member max_throw_speed]), and its angular
## velocity times [member throw_angular_scale]. A body a [GXDKSnapZone] is about to take is left
## alone.[br][br]
## [b]Cost.[/b] It only runs physics frames while a [GXDKPickup] or a [GXDKLongReach] has the body
## (they call [method wake]) and on the frame it is let go: a body nobody holds costs nothing per
## frame.[br][br]
## [b]Throw help.[/b] With [member throw_help_group], a throw whose direction passes within
## [member throw_help_angle] of a [Node3D] in that group (seen from above, along the gravity) is
## bent towards it: the velocity that reaches it with the same speed (the arc closer to the
## thrown one), or only the direction when it is too far for that speed, mixed by
## [member throw_help_strength].

## Emitted when the two-hand scale changes.
signal scale_changed(scale: float)

## Emitted when the body is let go with a tuned throw.
signal thrown(linear_velocity: Vector3, angular_velocity: Vector3)

## Emitted when the throw help bends a throw towards [param target].
signal throw_helped(target: Node3D)

## Axes for [member lock_position] and [member lock_rotation].
enum Axis {
	X = 1,
	Y = 2,
	Z = 4,
}

## Space in which the locked axes are measured.
enum ConstraintSpace {
	## The world's axes.
	WORLD,
	## The axes of the body's parent [Node3D] (moving with it).
	PARENT,
	## The body's own axes at the moment it was grabbed.
	GRAB,
}

@export_group("Locks")

## Position axes that do not move while the body is held.
@export_flags("X:1", "Y:2", "Z:4") var lock_position: int = 0

## Rotation axes that do not turn while the body is held (as Euler angles, YXZ order).
@export_flags("X:1", "Y:2", "Z:4") var lock_rotation: int = 0

## Space in which the locked axes are measured.
@export var constraint_space: ConstraintSpace = ConstraintSpace.GRAB

@export_group("Two-hand scale")

## Holding the body with two hands, moving them apart or together scales it.
@export var two_hand_scale: bool = false

## Smallest scale, relative to the body as it was made.
@export_range(0.05, 1.0, 0.01, "or_greater") var min_scale: float = 0.5

## Largest scale, relative to the body as it was made.
@export_range(1.0, 10.0, 0.01, "or_greater") var max_scale: float = 2.0

@export_group("Throw")

## When the last hand lets go, the body leaves with the tuned velocity below. Off, it keeps the
## velocity it had (as without this node).
@export var tune_throw: bool = true

## Multiplier of the throw velocity.
@export_range(0.0, 5.0, 0.01, "or_greater") var throw_velocity_scale: float = 1.0

## Number of physics frames whose velocity is averaged (1: the last one only).
@export_range(1, 30, 1) var throw_smoothing_frames: int = 5

## Multiplier of the angular velocity on release (0: it leaves without spinning).
@export_range(0.0, 5.0, 0.01, "or_greater") var throw_angular_scale: float = 1.0

## Highest throw speed, in m/s. 0: no limit.
@export_range(0.0, 50.0, 0.1, "or_greater", "suffix:m/s") var max_throw_speed: float = 0.0

@export_group("Throw help")

## Group of the [Node3D]s a throw is helped towards (targets, baskets). Empty: no help.
@export var throw_help_group: StringName = &""

## Largest angle between the throw and a target, seen along the gravity, for the help to act.
@export_range(0.0, 45.0, 0.1, "radians_as_degrees") var throw_help_angle: float = deg_to_rad(15.0)

## How much the throw is bent: 0 not at all, 1 fully onto the target.
@export_range(0.0, 1.0, 0.01) var throw_help_strength: float = 1.0

## Targets further than this are not helped towards, in metres.
@export_range(0.5, 100.0, 0.1, "or_greater", "suffix:m") var throw_help_max_distance: float = 15.0

## Slower releases are drops, not throws: no help.
@export_range(0.0, 10.0, 0.1, "suffix:m/s") var throw_help_min_speed: float = 1.0

@export_group("")

var _held: bool = false
var _has_reference: bool = false
# Body transform at the grab, relative to its parent Node3D (or the world).
var _reference: Transform3D
var _linear_samples: Array[Vector3] = []
var _angular_samples: Array[Vector3] = []
var _scale: float = 1.0
var _scale_start: float = 1.0
var _scale_start_distance: float = 0.0
var _originals: Dictionary[Node3D, Transform3D] = {}
# Physics frame of the last tick, so a frame is never counted twice (see wake()).
var _ticked_frame: int = -1


## Returns [param target] (where the hand wants the body) with the locked axes kept as they were
## at the grab. [GXDKPickup] and [GXDKLongReach] call it every physics frame while they hold the
## body.
func constrain_target(target: Transform3D) -> Transform3D:
	if lock_position == 0 and lock_rotation == 0:
		return target
	var body := get_parent() as Node3D
	if not body:
		return target
	_ensure_reference()
	var reference := _parent_transform() * _reference
	var frame := _frame(reference)
	if lock_position != 0:
		var inverse := frame.affine_inverse()
		var local := inverse * target.origin
		var locked := inverse * reference.origin
		for axis in 3:
			if lock_position & (1 << axis):
				local[axis] = locked[axis]
		target.origin = frame * local
	if lock_rotation != 0:
		var frame_basis := frame.basis.orthonormalized()
		var reference_basis := frame_basis.inverse() * reference.basis.orthonormalized()
		var target_basis := frame_basis.inverse() * target.basis.orthonormalized()
		var euler := (target_basis * reference_basis.inverse()).get_euler()
		for axis in 3:
			if lock_rotation & (1 << axis):
				euler[axis] = 0.0
		target.basis = frame_basis * Basis.from_euler(euler) * reference_basis
	return target


## True while a hand holds the body (or a [GXDKLongReach] holds it at range).
func is_held() -> bool:
	return _held


## Starts the per-frame work: [GXDKPickup] and [GXDKLongReach] call it when they take the body, and
## it stops by itself once nothing has the body. With [param this_frame], called during the
## physics frame before this node's turn (as [GXDKLongReach] does), the current frame counts too.
func wake(this_frame: bool = false) -> void:
	if Engine.is_editor_hint() or is_physics_processing():
		return
	set_physics_process(true)
	if this_frame:
		# A node turned on during the physics frame only processes from the next one.
		_physics_process(get_physics_process_delta_time())


## The two-hand scale, relative to the body as it was made.
func get_hold_scale() -> float:
	return _scale


## Scales the body's children to [param value] (clamped to [member min_scale] and
## [member max_scale]).
func set_hold_scale(value: float) -> void:
	value = clampf(value, min_scale, max_scale)
	if is_equal_approx(value, _scale):
		return
	_scale = value
	_apply_scale()
	scale_changed.emit(_scale)


## Puts the body back at its original size.
func reset_scale() -> void:
	_scale_start_distance = 0.0
	if is_equal_approx(_scale, 1.0):
		return
	_scale = 1.0
	_apply_scale()
	scale_changed.emit(_scale)


## The velocity the body would leave with if it were let go now (smoothed, scaled and limited).
func get_throw_velocity() -> Vector3:
	var velocity := _mean(_linear_samples) * throw_velocity_scale
	if max_throw_speed > 0.0 and velocity.length() > max_throw_speed:
		velocity = velocity.normalized() * max_throw_speed
	return velocity


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := super()
	if min_scale > max_scale:
		warnings.push_back("min_scale is larger than max_scale.")
	return warnings


func _enter_tree() -> void:
	# One tick decides: it stops at once unless something has the body (or it was held).
	if not Engine.is_editor_hint():
		set_physics_process(true)


func _ready() -> void:
	if Engine.is_editor_hint():
		set_physics_process(false)
		return
	# After the pickups (-91) and the long reach (-90) moved the body.
	process_physics_priority = -80


func _physics_process(_delta: float) -> void:
	var frame := Engine.get_physics_frames()
	if frame == _ticked_frame:
		return
	_ticked_frame = frame
	var body := get_parent() as PhysicsBody3D
	if not body or not (body is RigidBody3D or body is PhysicalBone3D):
		set_physics_process(false)
		return
	var held := _is_held_now(body)
	if held:
		_ensure_reference()
		_linear_samples.push_back(body.linear_velocity)
		_angular_samples.push_back(body.angular_velocity)
		while _linear_samples.size() > throw_smoothing_frames:
			_linear_samples.pop_front()
			_angular_samples.pop_front()
		if two_hand_scale:
			_update_two_hand_scale(body)
	elif _held:
		_on_released(body)
	_held = held
	# Nothing has the body: no more ticks until a pickup or a long reach takes it (wake()).
	if not held and not GXDKPickup.picked_up_by(body) and not GXDKLongReach.reached_by(body):
		set_physics_process(false)


func _is_held_now(body: PhysicsBody3D) -> bool:
	var pickup := GXDKPickup.picked_up_by(body)
	if pickup:
		return not pickup.is_climbing() and not grab_as_static_body \
			and not (body is RigidBody3D and body.freeze)
	var reach := GXDKLongReach.reached_by(body)
	return reach != null and reach.get_mode() == GXDKReachable.Mode.HOLD_AT_RANGE


## The target of [member throw_help_group] a throw from [param from] with [param velocity] would
## be helped towards, or null.
func find_throw_target(from: Vector3, velocity: Vector3) -> Node3D:
	if throw_help_group == &"" or throw_help_strength <= 0.0 or not is_inside_tree():
		return null
	if velocity.length() < maxf(throw_help_min_speed, 0.001):
		return null
	var up := _up()
	var flat := velocity - up * velocity.dot(up)
	var best: Node3D
	var best_angle := throw_help_angle
	for node in get_tree().get_nodes_in_group(throw_help_group):
		var target := node as Node3D
		if not target or not target.is_inside_tree() or target == get_parent():
			continue
		var to := target.global_position - from
		var distance := to.length()
		if distance < 0.05 or distance > throw_help_max_distance:
			continue
		var flat_to := to - up * to.dot(up)
		var angle := flat.angle_to(flat_to) if flat.length() > 0.01 and flat_to.length() > 0.01 \
			else velocity.angle_to(to)
		if angle <= best_angle:
			best_angle = angle
			best = target
	return best


## The velocity with the speed of [param velocity] that takes a body from [param from] to
## [param to] under [param gravity] (of the two arcs, the one closer to [param velocity]). When it
## is too far for that speed, [param velocity] turned towards [param to] around the gravity.
static func aim_velocity(from: Vector3, to: Vector3, velocity: Vector3,
		gravity: Vector3) -> Vector3:
	var speed := velocity.length()
	var delta := to - from
	var g := gravity.length()
	if g < 0.001:
		return delta.normalized() * speed
	var up := -gravity / g
	var height := delta.dot(up)
	var flat := delta - up * height
	var x := flat.length()
	if x < 0.001:
		return velocity
	var forward := flat / x
	var speed2 := speed * speed
	var discriminant := speed2 * speed2 - g * (g * x * x + 2.0 * height * speed2)
	var thrown_up := velocity.dot(up)
	if discriminant < 0.0:
		# Out of reach: keep the rise, aim the rest at the target.
		var rest := sqrt(maxf(speed2 - thrown_up * thrown_up, 0.0))
		return forward * rest + up * thrown_up
	var root := sqrt(discriminant)
	var low := atan2(speed2 - root, g * x)
	var high := atan2(speed2 + root, g * x)
	var thrown_angle := asin(clampf(thrown_up / maxf(speed, 0.001), -1.0, 1.0))
	var angle := low if absf(low - thrown_angle) <= absf(high - thrown_angle) else high
	return (forward * cos(angle) + up * sin(angle)) * speed


func _on_released(body: PhysicsBody3D) -> void:
	_has_reference = false
	_scale_start_distance = 0.0
	var linear: Vector3 = get_throw_velocity() if tune_throw else body.linear_velocity
	var angular: Vector3 = _mean(_angular_samples) * throw_angular_scale if tune_throw \
		else body.angular_velocity
	var had_samples := not _linear_samples.is_empty()
	_linear_samples.clear()
	_angular_samples.clear()
	if not had_samples:
		return
	if GXDKSnapZone.captured_by(body) or GXDKSnapZone.closest_to(body):
		return
	if body is RigidBody3D and body.freeze:
		return
	var target := find_throw_target(body.global_position, linear)
	if not tune_throw and not target:
		return
	if target:
		var aimed := aim_velocity(body.global_position, target.global_position, linear,
			_gravity(body))
		linear = linear.lerp(aimed, throw_help_strength)
	body.linear_velocity = linear
	body.angular_velocity = angular
	if target:
		throw_helped.emit(target)
	thrown.emit(linear, angular)


func _update_two_hand_scale(body: PhysicsBody3D) -> void:
	var primary := GXDKPickup.picked_up_by(body, GXDKPickup.PickedUpByMode.PRIMARY)
	var secondary := GXDKPickup.picked_up_by(body, GXDKPickup.PickedUpByMode.SECONDARY)
	if not primary or not secondary:
		_scale_start_distance = 0.0
		return
	var distance := primary.get_controller_target().origin.distance_to(
		secondary.get_controller_target().origin)
	if distance < 0.01:
		return
	if _scale_start_distance <= 0.0:
		_scale_start_distance = distance
		_scale_start = _scale
		return
	set_hold_scale(_scale_start * distance / _scale_start_distance)


func _apply_scale() -> void:
	var body := get_parent()
	if not body:
		return
	for child in body.get_children():
		var node := child as Node3D
		if not node or not node.is_inside_tree():
			continue
		if not _originals.has(node):
			_originals[node] = node.transform
		var original: Transform3D = _originals[node]
		if node is GXDKGrabPoint or node is GXDKSnapPoint or node is Marker3D:
			node.transform = Transform3D(original.basis, original.origin * _scale)
		else:
			node.transform = Transform3D(original.basis * _scale, original.origin * _scale)


func _ensure_reference() -> void:
	if _has_reference:
		return
	var body := get_parent() as Node3D
	if not body:
		return
	_reference = _parent_transform().affine_inverse() * body.global_transform
	_has_reference = true


# The global transform of the body's parent Node3D, or the identity.
func _parent_transform() -> Transform3D:
	var body := get_parent() as Node3D
	var parent := body.get_parent() as Node3D if body else null
	return parent.global_transform if parent else Transform3D()


func _frame(reference: Transform3D) -> Transform3D:
	match constraint_space:
		ConstraintSpace.PARENT:
			var parent := _parent_transform()
			return Transform3D(parent.basis.orthonormalized(), parent.origin)
		ConstraintSpace.GRAB:
			return Transform3D(reference.basis.orthonormalized(), reference.origin)
	return Transform3D()


# The gravity on the body (with its areas and gravity scale), or the project's.
func _gravity(body: PhysicsBody3D) -> Vector3:
	var state := PhysicsServer3D.body_get_direct_state(body.get_rid())
	if state and state.total_gravity.length() > 0.001:
		return state.total_gravity
	var scale := 1.0
	if body is RigidBody3D:
		scale = body.gravity_scale
	return ProjectSettings.get_setting("physics/3d/default_gravity", 9.8) * scale \
		* ProjectSettings.get_setting("physics/3d/default_gravity_vector", Vector3.DOWN)


# The up direction, against the gravity on the body.
func _up() -> Vector3:
	var body := get_parent() as PhysicsBody3D
	var gravity := _gravity(body) if body else Vector3.DOWN
	return -gravity.normalized() if gravity.length() > 0.001 else Vector3.UP


static func _mean(samples: Array[Vector3]) -> Vector3:
	if samples.is_empty():
		return Vector3()
	var sum := Vector3()
	for sample in samples:
		sum += sample
	return sum / samples.size()
