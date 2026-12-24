#-------------------------------------------------------------------------------
# gxdk_seat_anchor.gd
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
class_name GXDKSeatAnchor
extends Marker3D

## A place to put the player: a seat, a bed, a spot for a cutscene, a spawn point.
##
## [method seat] puts the player's [CharacterBody3D] on this marker (keep it upright: its -Z is
## where the player faces), waits for a valid and steady head pose, turns the [XROrigin3D] so the
## view faces the marker's -Z and sets the eyes [member eye_height] above the marker. With
## [member hold_body] the [GXDKLocomotionHandler] holds the body there
## ([method GXDKLocomotionHandler.hold_body]: no gravity, providers or
## [GXDKPhysicalMovementHandler]; the head still moves freely), and with [member stop_locomotion]
## it turns [member GXDKLocomotionHandler.locomotion_enabled] off. [method release] gives all of it
## back.[br][br]
## Without XR (no interface initialised) it does not wait: it uses the head as it is now (the
## [GXDKDesktopSimulator]'s, or the camera's local pose), so [method seat] returns at once.[br]
## Without [member hold_body] the player stands: the neck goes above the marker, the
## [GXDKPhysicalMovementHandler] keeps moving the body under the head, and [member eye_height]
## (if above 0) becomes its [member GXDKPhysicalMovementHandler.player_target_eye_height] until
## [method release].

## Emitted when the player is placed (after the head pose is known).
signal seated(player: CharacterBody3D)
## Emitted by [method release].
signal released(player: CharacterBody3D)

#region Export variables
## Height of the eyes above the marker (m). 0 keeps the player's own height.
@export_range(0.0, 2.5, 0.01, "suffix:m") var eye_height: float = 1.2

## The locomotion handler holds the body on the marker while seated.
@export var hold_body: bool = true

## Turn [member GXDKLocomotionHandler.locomotion_enabled] off while seated.
@export var stop_locomotion: bool = true

## Player to seat when [method seat] gets none (if empty, the first [XROrigin3D] whose parent is a
## [CharacterBody3D]).
@export var player: CharacterBody3D

## Seat the player when this node is ready.
@export var seat_on_ready: bool = false

@export_group("Head pose")

## Most process frames to wait for a steady head pose (with XR). If it never settles, the last
## valid pose is used.
@export_range(0, 600, 1) var max_wait_frames: int = 120

## Frames in a row the head has to stay within [member steady_distance].
@export_range(1, 60, 1) var steady_frames: int = 8

## Most the head can move between frames and still count as steady (m).
@export_range(0.001, 0.1, 0.001, "suffix:m") var steady_distance: float = 0.01
#endregion

#region Private variables
var _seated_player: CharacterBody3D
var _handler: GXDKLocomotionHandler
var _movement: GXDKPhysicalMovementHandler
# Each seat() or release() cancels the head wait of the previous seat().
var _seat_id: int = 0
var _stopped_locomotion: bool = false
var _locomotion_was: bool = true
var _changed_eye_height: bool = false
var _eye_height_was: float = 0.0
#endregion

#region Public functions
## Puts [param p_player] (or [member player]) on this marker. A coroutine: with XR it returns once
## the head pose is steady (or after [member max_wait_frames]); without XR at once. Returns false
## if there is no player, or another [method seat] or [method release] came meanwhile.
func seat(p_player: CharacterBody3D = null) -> bool:
	var body: CharacterBody3D = p_player if p_player else player
	if not body:
		body = _find_player()
	if not body or not is_inside_tree():
		push_warning("GXDKSeatAnchor: no player to seat")
		return false
	if _seated_player and _seated_player != body:
		release()
	_seat_id += 1
	var id: int = _seat_id
	_seated_player = body
	_handler = GXDKLocomotionHandler.get_locomotion_handler(body)
	_movement = _find_movement_handler(body)
	if _handler:
		if hold_body:
			_handler.hold_body(self)
		if stop_locomotion and not _stopped_locomotion:
			_stopped_locomotion = true
			_locomotion_was = _handler.locomotion_enabled
			_handler.locomotion_enabled = false

	body.velocity = Vector3.ZERO
	body.global_transform = Transform3D(global_basis.orthonormalized(), global_position)

	var head: Variant = await _wait_for_head(body, id)
	if id != _seat_id or not is_instance_valid(body):
		return false
	if head != null:
		_place_view(body, head)
	seated.emit(body)
	return true


## Gives the player back: the handler stops holding the body, locomotion goes back to how it was
## and the player's own eye height is restored. Cancels a [method seat] still waiting.
func release() -> void:
	_seat_id += 1
	var body: CharacterBody3D = _seated_player
	if not body:
		return
	_seated_player = null
	if is_instance_valid(_handler):
		_handler.release_body(self)
		if _stopped_locomotion:
			_handler.locomotion_enabled = _locomotion_was
	_stopped_locomotion = false
	if _changed_eye_height and is_instance_valid(_movement):
		_movement.player_target_eye_height = _eye_height_was
	_changed_eye_height = false
	_handler = null
	_movement = null
	if is_instance_valid(body):
		released.emit(body)


## True while a player is seated here (from [method seat] until [method release]).
func is_seated() -> bool:
	return is_instance_valid(_seated_player)


## The player seated here, or null.
func get_seated_player() -> CharacterBody3D:
	return _seated_player if is_instance_valid(_seated_player) else null
#endregion

#region Private functions
func _ready() -> void:
	if not Engine.is_editor_hint() and seat_on_ready:
		seat.call_deferred()


func _exit_tree() -> void:
	if not Engine.is_editor_hint():
		release()


# The first XROrigin3D whose parent is a CharacterBody3D.
func _find_player() -> CharacterBody3D:
	for origin in get_tree().root.find_children("*", "XROrigin3D", true, false):
		if origin.get_parent() is CharacterBody3D:
			return origin.get_parent()
	return null


func _find_origin(body: CharacterBody3D) -> XROrigin3D:
	for child in body.get_children():
		if child is XROrigin3D:
			return child
	return null


func _find_movement_handler(body: CharacterBody3D) -> GXDKPhysicalMovementHandler:
	var origin: XROrigin3D = _find_origin(body)
	if origin:
		for child in origin.get_children():
			if child is GXDKPhysicalMovementHandler:
				return child
	return null


# The head's pose in the origin's space, or null if there is none. With XR it waits for a steady
# one; without XR it takes the head as it is (the simulator's tracker, or the camera).
func _wait_for_head(body: CharacterBody3D, id: int) -> Variant:
	var xr: XRInterface = XRServer.primary_interface
	if not xr or not xr.is_initialized():
		var now: Variant = _head_pose()
		if now != null:
			return now
		var origin: XROrigin3D = _find_origin(body)
		if origin:
			for child in origin.get_children():
				if child is XRCamera3D:
					return (child as XRCamera3D).transform
		return null

	var last: Variant = null
	var steady: int = 0
	for i in max_wait_frames:
		var pose: Variant = _head_pose()
		if pose != null:
			var at: Vector3 = (pose as Transform3D).origin
			if last != null and at.distance_to((last as Transform3D).origin) < steady_distance:
				steady += 1
			else:
				steady = 1
			last = pose
			if steady >= steady_frames:
				return pose
		else:
			steady = 0
		await get_tree().process_frame
		if id != _seat_id or not is_inside_tree():
			return null
	return last if last != null else _head_pose()


# The head tracker's pose (in the origin's space), or null without tracking data.
func _head_pose() -> Variant:
	var tracker := XRServer.get_tracker(&"head") as XRPositionalTracker
	if not tracker:
		return null
	var pose: XRPose = tracker.get_pose(&"default")
	if not pose or not pose.has_tracking_data:
		return null
	return pose.get_adjusted_transform()


# Turns the origin so the view faces the body's -Z and puts the eyes (held) or the neck (standing)
# above the body's origin.
func _place_view(body: CharacterBody3D, head: Transform3D) -> void:
	var origin: XROrigin3D = _find_origin(body)
	if not origin:
		return
	var forward: Vector3 = -head.basis.z
	var turn := Basis()
	if Vector2(forward.x, forward.z).length_squared() > 0.0001:
		turn = Basis(Vector3.UP, -atan2(-forward.x, -forward.z))

	if hold_body or not _movement:
		var eyes: Vector3 = turn * head.origin
		var height: float = eye_height - eyes.y if eye_height > 0.0 else origin.transform.origin.y
		origin.transform = Transform3D(turn, Vector3(-eyes.x, height, -eyes.z))
		return

	var neck: Vector3 = turn * (head * _movement.player_neck_offset)
	origin.transform = Transform3D(turn, Vector3(-neck.x, origin.transform.origin.y, -neck.z))
	if eye_height > 0.0:
		if not _changed_eye_height:
			_changed_eye_height = true
			_eye_height_was = _movement.player_target_eye_height
		_movement.player_target_eye_height = eye_height
#endregion
