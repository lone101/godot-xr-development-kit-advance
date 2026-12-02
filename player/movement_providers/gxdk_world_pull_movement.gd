#-------------------------------------------------------------------------------
# gxdk_world_pull_movement.gd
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
class_name GXDKWorldPullMovement
extends GXDKMovementProvider

## Moves the player by pulling the world with the hands.
##
## Movement provider: holding the grip with an empty hand (in the air, not on something the hand
## would grab) anchors that hand to the world, and moving the hand moves the player the other way,
## as if pulling a rope. With two hands the player moves with the midpoint between them and turns
## around its up axis when the hands turn around each other ([member two_hand_turn]); with
## [member two_hand_scale] on, spreading or closing the hands also changes the
## [member XROrigin3D.world_scale] (spreading them makes the world bigger).[br][br]
## It goes as a child of the player's [CharacterBody3D], next to its [GXDKLocomotionHandler], and
## reads the grip of its [GXDKCollisionHand]s ([member grip_action]). A hand whose [GXDKPickup]
## holds something, or has something to grab when the grip is pressed, does not pull: grabbing
## and climbing win. The same with a [GXDKLongReach] of the hand that is reaching a body, or has a
## candidate when the grip is pressed. A pull only starts on a new press of the grip.[br][br]
## While it pulls it takes control of the handler with [member priority] (5 by default), so
## walking (0) pauses; climbing (10), a teleport (20) and a mantle (30) pause it. The
## [GXDKComfortVignette] reacts to it like to any other movement, because it measures the
## [XROrigin3D]. Up is the body's up, so it works with any gravity.

## Emitted when a pull starts, and when a hand joins or leaves it, with the number of hands
## pulling (1 or 2).
signal pull_started(hands: int)
## Emitted when no hand pulls any more.
signal pull_ended

#region Export variables
@export_group("Input")

## Action of the [GXDKCollisionHand]s that pulls (a [code]float[/code] or a [code]bool[/code]).
@export var grip_action: String = "grip"

## Value of a [code]float[/code] [member grip_action] from which the grip counts as held.
@export_range(0.05, 1.0, 0.01) var grip_threshold: float = 0.7

## Pull with the left hand.
@export var left_hand: bool = true

## Pull with the right hand.
@export var right_hand: bool = true

@export_group("Movement")

## Pulling up or down moves the player up or down. Off, the pull only moves the player along the
## floor (across the body's up) and gravity keeps acting.
@export var move_vertically: bool = true

## While pulling with [member move_vertically], the player floats: gravity does not pull it down.
@export var cancel_gravity: bool = true

## Highest speed of the pull.
@export_range(0.1, 50.0, 0.1, "suffix:m/s") var max_speed: float = 10.0

## On letting go, the player keeps the speed of the pull (a throw). Off, it stops dead (more
## comfortable).
@export var keep_momentum: bool = false

@export_group("Two hands")

## With both hands pulling, turning the hands around each other turns the player around its up
## axis.
@export var two_hand_turn: bool = true

## With both hands pulling, spreading or closing them changes the
## [member XROrigin3D.world_scale] (spreading them makes the world bigger and the player smaller).
@export var two_hand_scale: bool = false

## Lowest [member XROrigin3D.world_scale] the scale reaches.
@export_range(0.01, 1.0, 0.01) var min_world_scale: float = 0.25

## Highest [member XROrigin3D.world_scale] the scale reaches.
@export_range(1.0, 100.0, 0.01) var max_world_scale: float = 4.0
#endregion

#region Private variables
# Hands that pull now
var _pulling: Array[GXDKCollisionHand] = []
# Grip held last frame, per hand
var _was_held: Dictionary[GXDKCollisionHand, bool] = {}
# Anchors in the world: one hand's position, or the midpoint and direction of two hands
var _anchor: Vector3
var _anchor_dir: Vector3
# Scale and distance between the hands (without world scale) when two hands started pulling
var _anchor_scale: float = 1.0
var _anchor_distance: float = 0.0
# Physics frame of our last processing (to re-anchor after a pause)
var _last_frame: int = -1
# Nodes found under the body, rebuilt when a node enters or leaves it
var _watcher := GXDKSubtreeWatcher.new()
var _cache_dirty: bool = true
var _all_hands: Array[GXDKCollisionHand] = []
var _pickups: Dictionary[GXDKCollisionHand, Array] = {}
var _reaches: Dictionary[GXDKCollisionHand, Array] = {}
var _xr_origin: XROrigin3D
#endregion


#region Public functions
## Returns true while at least one hand pulls.
func is_pulling() -> bool:
	return not _pulling.is_empty()


## Returns the hands that pull now.
func get_pulling_hands() -> Array[GXDKCollisionHand]:
	return _pulling.duplicate()


## Stops the pull now (the hands have to press the grip again).
func stop_pull() -> void:
	if _pulling.is_empty():
		return
	_pulling.clear()
	release_control()
	pull_ended.emit()
#endregion


#region Private functions
# Pull has a low priority by default: only walking (0) pauses while it pulls.
func _init() -> void:
	priority = 5


func _enter_tree() -> void:
	super()
	_cache_dirty = true
	if not Engine.is_editor_hint() and _character_body:
		if not _watcher.changed.is_connected(_on_subtree_changed):
			_watcher.changed.connect(_on_subtree_changed)
		_watcher.watch(_character_body)


func _exit_tree() -> void:
	_pulling.clear()
	_was_held.clear()
	_watcher.unwatch()
	_clear_cache()
	super()


func _process_locomotion(delta: float) -> void:
	if not enabled or not _character_body or not _locomotion_handler or delta <= 0.0:
		if not _pulling.is_empty():
			_end_pull()
		return

	# After a pause (another movement had control) the anchors are stale.
	var frame := Engine.get_physics_frames()
	var resumed := _last_frame >= 0 and frame - _last_frame > 1
	_last_frame = frame

	var count := _pulling.size()
	var changed := resumed
	var hands := _hands()
	for hand in _pulling.duplicate():
		if not hands.has(hand) or not _is_held(hand) or not _is_free(hand, false):
			_pulling.erase(hand)
			changed = true
	for hand in hands:
		var held := _is_held(hand)
		var pressed: bool = held and not _was_held.get(hand, false)
		_was_held[hand] = held
		if pressed and not _pulling.has(hand) and _is_free(hand, true):
			_pulling.append(hand)
			changed = true

	if _pulling.is_empty():
		if changed:
			_end_pull()
		return

	if changed:
		_set_anchors()
		take_control()
		if _pulling.size() != count:
			pull_started.emit(_pulling.size())
		return

	_pull(delta)


# Hands of the player that may pull.
func _hands() -> Array[GXDKCollisionHand]:
	_update_cache()
	var result: Array[GXDKCollisionHand] = []
	for hand in _all_hands:
		if (hand.hand == 0 and left_hand) or (hand.hand == 1 and right_hand):
			result.append(hand)
	return result


func _on_subtree_changed(_node: Node) -> void:
	_cache_dirty = true


func _clear_cache() -> void:
	_cache_dirty = true
	_all_hands.clear()
	_pickups.clear()
	_reaches.clear()
	_xr_origin = null


# Finds the hands (with their pickups and long reaches) and the origin under the body again, only
# after something entered or left it.
func _update_cache() -> void:
	if not _cache_dirty:
		return
	_clear_cache()
	_cache_dirty = false
	if not _character_body:
		return
	for node in _character_body.find_children("*", "GXDKCollisionHand", true, false):
		var hand := node as GXDKCollisionHand
		_all_hands.append(hand)
		_pickups[hand] = hand.find_children("*", "GXDKPickup", true, false)
		_reaches[hand] = hand.find_children("*", "GXDKLongReach", true, false)
	for node in _character_body.find_children("*", "XROrigin3D", true, false):
		_xr_origin = node as XROrigin3D
		break


func _is_held(hand: GXDKCollisionHand) -> bool:
	var value: Variant = hand.get_input(grip_action)
	if value is bool:
		return value
	if value is float:
		return value >= grip_threshold
	return false


# A hand is free when its pickup holds nothing and its long reach reaches nothing (and, when
# starting, neither has something to take: the grip is theirs).
func _is_free(hand: GXDKCollisionHand, starting: bool) -> bool:
	_update_cache()
	for node in _pickups.get(hand, []):
		var pickup: GXDKPickup = node as GXDKPickup if is_instance_valid(node) else null
		if not pickup:
			continue
		if pickup.has_picked_up():
			return false
		if starting and pickup.enabled and pickup.get_closest_body():
			return false
	for node in _reaches.get(hand, []):
		var reach: GXDKLongReach = node as GXDKLongReach if is_instance_valid(node) else null
		if not reach:
			continue
		if reach.is_reaching():
			return false
		if starting and reach.get_candidate():
			return false
	return true


func _hand_position(hand: GXDKCollisionHand) -> Vector3:
	return hand.get_tracked_transform(true).origin


# Distance between the two hands without world scale (in the real world).
func _real_distance() -> float:
	var a := _pulling[0].get_pose()
	var b := _pulling[1].get_pose()
	if a and b:
		return a.transform.origin.distance_to(b.transform.origin)
	var scale := _world_scale()
	return _hand_position(_pulling[0]).distance_to(_hand_position(_pulling[1])) / scale


func _origin() -> XROrigin3D:
	_update_cache()
	return _xr_origin if is_instance_valid(_xr_origin) else null


func _world_scale() -> float:
	var origin := _origin()
	return origin.world_scale if origin else 1.0


func _set_anchors() -> void:
	var up := _up()
	if _pulling.size() == 1:
		_anchor = _hand_position(_pulling[0])
		return
	var a := _hand_position(_pulling[0])
	var b := _hand_position(_pulling[1])
	_anchor = (a + b) * 0.5
	_anchor_dir = (b - a).slide(up)
	_anchor_scale = _world_scale()
	_anchor_distance = _real_distance()


func _pull(delta: float) -> void:
	var up := _up()
	var body_position := _character_body.global_position
	var target: Vector3
	if _pulling.size() == 1:
		target = _hand_position(_pulling[0])
	else:
		var a := _hand_position(_pulling[0])
		var b := _hand_position(_pulling[1])
		target = (a + b) * 0.5
		if two_hand_turn:
			var dir := (b - a).slide(up)
			if dir.length_squared() > 0.0001 and _anchor_dir.length_squared() > 0.0001:
				var angle := dir.signed_angle_to(_anchor_dir, up)
				if absf(angle) > 0.0001:
					# Turn around the midpoint: the body turns and moves around it.
					var turn := Basis(up, angle)
					_character_body.global_basis = turn * _character_body.global_basis
					body_position = target + turn * (body_position - target)
		if two_hand_scale and _anchor_distance > 0.001:
			var origin := _origin()
			var distance := _real_distance()
			if origin and distance > 0.001:
				origin.world_scale = clampf(_anchor_scale * _anchor_distance / distance,
					min_world_scale, max_world_scale)

	var offset := _anchor - target + (body_position - _character_body.global_position)
	var velocity := offset / delta
	if not move_vertically:
		velocity = velocity.slide(up)
	velocity = velocity.limit_length(max_speed)
	if not move_vertically:
		# Keep falling (or jumping) along the up axis.
		velocity += up * _character_body.velocity.dot(up)
	elif cancel_gravity:
		# The handler adds gravity after us: compensate it.
		velocity -= _character_body.get_gravity() * delta
	_character_body.velocity = velocity


func _end_pull() -> void:
	_pulling.clear()
	if not keep_momentum and _character_body:
		var up := _up()
		if move_vertically:
			_character_body.velocity = Vector3()
		else:
			_character_body.velocity = up * _character_body.velocity.dot(up)
	release_control()
	pull_ended.emit()


func _up() -> Vector3:
	return _character_body.global_basis.y.normalized()
#endregion
