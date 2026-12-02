#-------------------------------------------------------------------------------
# gxdk_walk_movement.gd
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
class_name GXDKWalkMovement
extends GXDKMovementProvider

## Two-stick walking: walk with one stick and turn, jump and crouch with the other.
##
## Movement provider for scenes where the player is on the ground. It goes as a child (or
## descendant) of the player's [CharacterBody3D], next to its [GXDKLocomotionHandler], which
## applies gravity and calls [method CharacterBody3D.move_and_slide]: this node only adjusts
## [member CharacterBody3D.velocity] and turns the body.[br][br]
## [b]Walk stick[/b] ([member move_hand], the left one by default): forwards, backwards and
## sideways, only with the feet on the ground. Releasing it stops the player dead (no inertia,
## better for comfort): it takes away the speed it gave, and only that. A speed that does not come
## from walking (a knockback from the game, the momentum of [GXDKWorldPullMovement], sliding down
## a slope) is left to the floor's friction of the [GXDKLocomotionHandler]; while the stick is
## pushed, walking sets the horizontal speed.[br]
## [b]Turn stick[/b] ([member turn_hand], the right one by default), X axis: snap turns of
## [member snap_turn_angle] (one step per push; release it for the next) or smooth, according to
## [member turn_mode]. Y axis, if enabled: up jumps ([member jump_enabled]) and down toggles
## crouching ([member crouch_enabled]), which only lowers the speed; the headset still gives the
## camera height.[br][br]
## It reads the controllers from the [XRServer] hand trackers, so it needs no [XRController3D]
## nodes in the rig and works the same with [GXDKDesktopSimulator].

## Emitted on a snap turn, with the angle turned (radians; positive, to the left).
signal snap_turned(angle: float)
## Emitted when jumping.
signal jumped
## Emitted when crouching or standing up.
signal crouch_changed(is_crouched: bool)

## Hand of a stick.
enum Hand {
	## Left controller.
	LEFT,
	## Right controller.
	RIGHT,
}

## How the stick turns.
enum TurnMode {
	## In steps of [member snap_turn_angle]: the most comfortable for most people.
	SNAP,
	## Continuous, at [member smooth_turn_speed] per second when fully pushed.
	SMOOTH,
	## No turning with the stick (only turning for real).
	NONE,
}

## Where "forwards" is when walking.
enum MoveDirection {
	## Where the body faces. In the GXDK rig, [GXDKPhysicalMovementHandler] turns the body with
	## the head, so it is where you look (without pitch).
	BODY,
	## Where the walk controller points ([code]aim[/code] pose), horizontally.
	CONTROLLER,
}

#region Export variables
@export_group("Input")

## [code]Vector2[/code] action of the OpenXR action map that moves (the stick).
@export var move_action: String = "primary"

## Controller whose stick walks.
@export var move_hand: Hand = Hand.LEFT

## [code]Vector2[/code] action that turns, jumps and crouches. It can be the same as
## [member move_action] if the sticks belong to different hands.
@export var turn_action: String = "primary"

## Controller whose stick turns.
@export var turn_hand: Hand = Hand.RIGHT

## Dead zone of the walk stick (radial). Below it there is no walking; above it, the speed is
## spread from 0 to 1.
@export_range(0.0, 0.9, 0.01) var move_dead_zone: float = 0.15

## Push of the turn stick from which a snap turn, a jump or a crouch counts.
@export_range(0.1, 1.0, 0.01) var press_threshold: float = 0.6

## Push below which the turn stick counts as released and re-arms.
@export_range(0.0, 0.9, 0.01) var release_threshold: float = 0.3

@export_group("Movement")

## Forwards speed with the stick fully pushed.
@export_range(0.0, 10.0, 0.1, "suffix:m/s") var forward_speed: float = 2.5

## Backwards speed with the stick fully pushed (walking backwards causes more sickness).
@export_range(0.0, 10.0, 0.1, "suffix:m/s") var backward_speed: float = 2.0

## Sideways speed with the stick fully pushed.
@export_range(0.0, 10.0, 0.1, "suffix:m/s") var strafe_speed: float = 2.0

## Acceleration towards the stick's speed. 0 = instant: starts and stops dead, the most
## comfortable in VR (acceleration is what causes sickness).
@export_range(0.0, 100.0, 0.1, "suffix:m/s²") var acceleration: float = 0.0

## Where "forwards" is.
@export var move_direction: MoveDirection = MoveDirection.BODY

@export_group("Turning")

## How the stick turns.
@export var turn_mode: TurnMode = TurnMode.SNAP:
	set(value):
		turn_mode = value
		notify_property_list_changed()

## Angle of each snap turn.
@export_range(5.0, 180.0, 0.1, "radians_as_degrees") var snap_turn_angle: float = deg_to_rad(30.0)

## Smooth turn speed with the stick fully pushed.
@export_range(0.0, 360.0, 0.1, "radians_as_degrees", "suffix:°/s")
var smooth_turn_speed: float = deg_to_rad(90.0)

@export_group("Jump and crouch")

## If enabled, the turn stick up jumps (only with the feet on the ground).
## Off by default: jumping with the stick makes many people sick.
@export var jump_enabled: bool = false:
	set(value):
		jump_enabled = value
		notify_property_list_changed()

## Vertical speed of the jump. With [member keep_jump_impulse] the body rises its physical height,
## v² / 2g: with Earth's gravity (9.8 m/s²) 4 m/s rise about 0.8 m, 3.1 m/s about 0.5 m and
## 2.4 m/s about 0.3 m. For a height h, v = sqrt(2 g h).
@export_range(0.0, 20.0, 0.1, "suffix:m/s") var jump_velocity: float = 4.0

## If enabled, the jump keeps its impulse while [GXDKRaycastBody] still reports the floor, so it
## rises the height of [member jump_velocity]. Off, the raycast body brakes the start of the jump
## (4 m/s rise only about 0.27 m): for games tuned against that braked height.
@export var keep_jump_impulse: bool = true

## If enabled, the turn stick down toggles crouching.
@export var crouch_enabled: bool = false:
	set(value):
		crouch_enabled = value
		if not value:
			crouched = false
		notify_property_list_changed()

## Speed factor when crouched.
@export_range(0.0, 1.0, 0.01) var crouch_speed_factor: float = 0.5
#endregion

#region Public variables
## Whether the player is crouched (it only changes the speed). It can be set from the game.
var crouched: bool = false:
	set(value):
		if crouched == value:
			return
		crouched = value
		crouch_changed.emit(value)

## Multiplies the walking speed (1 = normal). To slow the player down from the game (an effect, a
## mud zone, a cutscene) without touching the configured speeds.
var speed_multiplier: float = 1.0
#endregion

#region Private variables
# One snap turn per push: it re-arms when the stick is released.
var _turn_ready: bool = true
# The same for jumping and crouching, on the Y axis of the turn stick.
var _jump_ready: bool = true
var _crouch_ready: bool = true
# Vertical speed the jump would have now without braking (0 = not jumping).
var _jump_speed: float = 0.0
# Horizontal velocity (global) walking gave the body, and the physics frame it was last called
var _walk_velocity: Vector3 = Vector3.ZERO
var _last_frame: int = -1
# Controller trackers of each hand, found again when the XRServer adds or removes one
var _trackers: Dictionary[Hand, XRControllerTracker] = {}
var _trackers_dirty: bool = true
#endregion

#region Public functions
## Horizontal speed the walk stick asks for now, in world space (without applying it).
func get_desired_velocity() -> Vector3:
	if not _character_body:
		return Vector3.ZERO
	var local := _desired_local_velocity(_get_stick(move_hand, move_action))
	return _move_basis() * local
#endregion

#region Private functions
# Verifies if we have a valid configuration.
func _get_configuration_warnings() -> PackedStringArray:
	var warnings := super._get_configuration_warnings()

	if move_action == turn_action and move_hand == turn_hand \
			and (turn_mode != TurnMode.NONE or jump_enabled or crouch_enabled):
		warnings.push_back("The move and turn sticks are the same: walking will also turn")
	if release_threshold >= press_threshold:
		warnings.push_back("release_threshold should be lower than press_threshold")

	# Return warnings
	return warnings


# Hide the properties that don't apply.
func _validate_property(property: Dictionary) -> void:
	var hidden := false
	match property.name:
		"snap_turn_angle":
			hidden = turn_mode != TurnMode.SNAP
		"smooth_turn_speed":
			hidden = turn_mode != TurnMode.SMOOTH
		"jump_velocity", "keep_jump_impulse":
			hidden = not jump_enabled
		"crouch_speed_factor":
			hidden = not crouch_enabled
	if hidden:
		property.usage = PROPERTY_USAGE_NONE


# Node was added to our scene tree
func _enter_tree() -> void:
	super._enter_tree()
	_turn_ready = true
	_jump_ready = true
	_crouch_ready = true
	_jump_speed = 0.0
	_walk_velocity = Vector3.ZERO
	_trackers_dirty = true
	if not Engine.is_editor_hint():
		for xr_signal: Signal in [XRServer.tracker_added, XRServer.tracker_removed,
				XRServer.tracker_updated]:
			if not xr_signal.is_connected(_on_trackers_changed):
				xr_signal.connect(_on_trackers_changed)


# Node was removed from our scene tree
func _exit_tree() -> void:
	for xr_signal: Signal in [XRServer.tracker_added, XRServer.tracker_removed,
			XRServer.tracker_updated]:
		if xr_signal.is_connected(_on_trackers_changed):
			xr_signal.disconnect(_on_trackers_changed)
	_trackers.clear()
	_trackers_dirty = true
	super._exit_tree()


## Called by our locomotion handler.
func _process_locomotion(delta: float) -> void:
	if not enabled or not _character_body or not _locomotion_handler:
		return

	# Paused or disabled last frame: what walking gave is gone or no longer ours.
	var frame := Engine.get_physics_frames()
	if frame - _last_frame > 1:
		_walk_velocity = Vector3.ZERO
	_last_frame = frame

	var turn := _get_stick(turn_hand, turn_action)
	_process_turn(turn.x, delta)
	_keep_jump(delta)
	_process_jump_and_crouch(turn.y)
	_process_move(_get_stick(move_hand, move_action), delta)


# Walking: only with the feet on the ground; in the air the current speed is kept.
func _process_move(stick: Vector2, delta: float) -> void:
	if not _locomotion_handler.is_on_floor():
		return

	var local_stick := _desired_local_velocity(stick)
	if local_stick == Vector3.ZERO:
		_brake(delta)
		return

	# Velocity in the body's space, so its vertical component is not touched (jump, gravity).
	var body_basis := _character_body.global_basis
	var local_velocity := body_basis.inverse() * _character_body.velocity
	var target := body_basis.inverse() * (_move_basis() * local_stick)
	if acceleration <= 0.0:
		local_velocity.x = target.x
		local_velocity.z = target.z
	else:
		local_velocity.x = move_toward(local_velocity.x, target.x, acceleration * delta)
		local_velocity.z = move_toward(local_velocity.z, target.z, acceleration * delta)
	_character_body.velocity = body_basis * local_velocity
	_walk_velocity = body_basis * Vector3(local_velocity.x, 0.0, local_velocity.z)


# Stick at rest: takes away the speed walking gave (at once, or at [member acceleration]), and
# only that: what is left of it along its direction, never more, so a knockback, a pull's
# momentum or a slide down a slope stay for the floor's friction.
func _brake(delta: float) -> void:
	if _walk_velocity == Vector3.ZERO:
		return
	var direction := _walk_velocity.normalized()
	var ours := clampf(_character_body.velocity.dot(direction), 0.0, _walk_velocity.length())
	var left := 0.0 if acceleration <= 0.0 else maxf(ours - acceleration * delta, 0.0)
	_character_body.velocity -= direction * (ours - left)
	_walk_velocity = direction * left


# Velocity in the "forwards" (-Z) space the stick asks for, with the dead zone applied.
func _desired_local_velocity(stick: Vector2) -> Vector3:
	var length := stick.length()
	if length <= move_dead_zone:
		return Vector3.ZERO
	# Spreads the travel left outside the dead zone from 0 to 1.
	var scaled := stick / length * minf((length - move_dead_zone) / (1.0 - move_dead_zone), 1.0)
	var factor := speed_multiplier * (crouch_speed_factor if crouched else 1.0)
	var forward := scaled.y * (forward_speed if scaled.y > 0.0 else backward_speed)
	return Vector3(scaled.x * strafe_speed, 0.0, -forward) * factor


# Basis of "forwards": the body's, or the walk controller's turned only about the body's axis.
func _move_basis() -> Basis:
	var body_basis := _character_body.global_basis
	if move_direction == MoveDirection.CONTROLLER:
		var tracker := _get_tracker(move_hand)
		var pose := tracker.get_pose(&"aim") if tracker else null
		if pose and pose.has_tracking_data:
			var aim := (XRServer.world_origin * pose.get_adjusted_transform()).basis
			var up := body_basis.y.normalized()
			var forward := (-aim.z).slide(up)
			if forward.length_squared() > 0.0001:
				forward = forward.normalized()
				return Basis(up.cross(-forward).normalized(), up, -forward)
	return body_basis.orthonormalized()


# Turning: in steps (one per push) or smooth, around the body's vertical axis. In the GXDK rig the
# body is under the neck, so it turns around the head.
func _process_turn(x: float, delta: float) -> void:
	match turn_mode:
		TurnMode.SNAP:
			if absf(x) >= press_threshold and _turn_ready:
				_turn_ready = false
				var angle := -signf(x) * snap_turn_angle
				_rotate_body(angle)
				snap_turned.emit(angle)
			elif absf(x) < release_threshold:
				_turn_ready = true
		TurnMode.SMOOTH:
			if absf(x) > release_threshold:
				_rotate_body(-x * smooth_turn_speed * delta)


func _rotate_body(angle: float) -> void:
	var body_basis := _character_body.global_basis
	_character_body.global_basis = body_basis.rotated(body_basis.y.normalized(), angle)


# Jump (up) and crouch (down, toggles), each once per push.
func _process_jump_and_crouch(y: float) -> void:
	if jump_enabled and y >= press_threshold and _jump_ready \
			and _locomotion_handler.is_on_floor():
		_jump_ready = false
		var body_basis := _character_body.global_basis
		var local_velocity := body_basis.inverse() * _character_body.velocity
		local_velocity.y = jump_velocity
		_character_body.velocity = body_basis * local_velocity
		_jump_speed = jump_velocity
		jumped.emit()
	elif crouch_enabled and y <= -press_threshold and _crouch_ready:
		_crouch_ready = false
		crouched = not crouched

	if absf(y) < release_threshold:
		_jump_ready = true
		_crouch_ready = true


# Keeps the jump rising while the handler still reports the floor. GXDKRaycastBody holds the body
# to the floor with a PID that rests it a few centimetres below and that, in that band, brakes the
# rise: without this, 4 m/s only rise 0.27 m instead of 0.8. It has to go after GXDKRaycastBody in
# the tree (in the prefab, any added child does) to correct its brake.
func _keep_jump(delta: float) -> void:
	if _jump_speed <= 0.0:
		return
	if not keep_jump_impulse:
		_jump_speed = 0.0
		return
	_jump_speed -= _character_body.get_gravity().length() * delta
	var on_floor := _locomotion_handler.is_on_floor()
	if _jump_speed <= 0.0 or not on_floor or _character_body.is_on_ceiling():
		_jump_speed = 0.0
		return
	var body_basis := _character_body.global_basis
	var local_velocity := body_basis.inverse() * _character_body.velocity
	local_velocity.y = maxf(local_velocity.y, _jump_speed)
	_character_body.velocity = body_basis * local_velocity


# Tracker of that hand's controller ([code]left_hand[/code] or [code]right_hand[/code] in OpenXR).
# XRServer.get_trackers() builds a Dictionary on each call: they are looked up again only when the
# server adds, removes or updates a tracker.
func _get_tracker(hand: Hand) -> XRControllerTracker:
	var wanted := _tracker_hand(hand)
	if not _trackers_dirty:
		var cached: XRControllerTracker = _trackers.get(hand)
		if not cached or cached.hand == wanted:
			return cached
	_trackers_dirty = false
	_trackers.clear()
	var trackers := XRServer.get_trackers(XRServer.TRACKER_CONTROLLER)
	for path in trackers:
		var tracker := trackers[path] as XRControllerTracker
		if not tracker:
			continue
		for side: Hand in [Hand.LEFT, Hand.RIGHT]:
			if tracker.hand == _tracker_hand(side) and not _trackers.has(side):
				_trackers[side] = tracker
	return _trackers.get(hand)


func _tracker_hand(hand: Hand) -> XRPositionalTracker.TrackerHand:
	if hand == Hand.LEFT:
		return XRPositionalTracker.TRACKER_HAND_LEFT
	return XRPositionalTracker.TRACKER_HAND_RIGHT


func _on_trackers_changed(_tracker_name: StringName, _type: int) -> void:
	_trackers_dirty = true


func _get_stick(hand: Hand, action: String) -> Vector2:
	var tracker := _get_tracker(hand)
	if not tracker:
		return Vector2.ZERO
	var value: Variant = tracker.get_input(action)
	return value if value is Vector2 else Vector2.ZERO
#endregion
