#-------------------------------------------------------------------------------
# gxdk_mantle_movement.gd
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
class_name GXDKMantleMovement
extends GXDKMovementProvider

## Mantle: climbing up over a ledge.
##
## Movement provider that puts the player on top of a ledge. While a hand climbs (a
## [GXDKPickup] holds a static handhold: a [StaticBody3D], or a [GXDKHandle] with
## [member GXDKHandle.climb_when_locked]) and the player pushes the body up until the head is
## [member head_above_ledge] above a walkable top surface next to that hand, it checks that the
## body fits up there and moves the player on top: behind a short fade ([constant FADE], the
## default) or with a smooth move ([constant SMOOTH]). Then the hands let go.[br][br]
## It goes as a child of the player's [CharacterBody3D], next to its [GXDKLocomotionHandler] and
## [b]after[/b] [GXDKRaycastBody]. It takes control of the handler with [member priority] (30 by
## default), so climbing (10), a teleport (20) and walking (0) pause while it moves the player.
## If it pauses anyway in the middle (a node with a higher priority takes control, or
## [member GXDKLocomotionHandler.locomotion_enabled] or [member enabled] goes off), it finishes at
## once: the player is put on top and the fade cleared, so the screen never stays dark.
## [br][br]
## [b]Per surface:[/b] a handhold in the [member exclude_group] group ([code]gxdk_no_mantle[/code])
## never mantles; with [member require_group] set, only the handholds in that group do.
## [method get_last_handhold] says which handhold the last mantle climbed from (fork issue #101).

## Emitted when the mantle starts, with the target position of the body (its feet).
signal mantle_started(target: Vector3)
## Emitted when the player is on top.
signal mantle_finished(target: Vector3)
## Emitted once per attempt when there is a ledge but the body does not fit on it.
signal mantle_blocked(target: Vector3)

## How the player gets on top.
enum Mode {
	FADE, ## The view fades to black, the player is moved and it fades back (more comfortable).
	SMOOTH, ## The body rises and moves forwards over [member move_duration].
}

## Phase of a running mantle.
enum MantleState { IDLE, FADE_OUT, MOVE, FADE_IN }

#region Export variables
## How the player gets on top.
@export var mode: Mode = Mode.FADE

@export_group("Ledge")

## How high above the ledge's top surface the head (the camera) must be pushed to mantle.
@export_range(0.0, 1.0, 0.01, "suffix:m") var head_above_ledge: float = 0.3

## Highest the top surface can be above the climbing hand (a handhold on the wall below the edge).
@export_range(0.0, 1.5, 0.01, "suffix:m") var max_ledge_above_hand: float = 0.5

## Lowest the top surface can be below the climbing hand.
@export_range(0.0, 1.0, 0.01, "suffix:m") var max_ledge_below_hand: float = 0.3

## How far past the hand (away from the body) the player lands on the ledge.
@export_range(0.1, 1.5, 0.01, "suffix:m") var ledge_depth: float = 0.4

## Only handholds in this group mantle (empty: all of them).
@export var require_group: StringName = &""

## Handholds in this group never mantle.
@export var exclude_group: StringName = &"gxdk_no_mantle"

@export_group("Motion")

## Duration of the fade out and of the fade in ([constant FADE]).
@export_range(0.0, 1.0, 0.01, "suffix:s") var fade_duration: float = 0.15

## Duration of the move ([constant SMOOTH]).
@export_range(0.05, 3.0, 0.01, "suffix:s") var move_duration: float = 0.5

## Render layers of the fade (like [GXDKEffectFade]: the spectator does not see it).
@export_flags_3d_render var fade_layers: int = 2
#endregion

#region Private variables
var _state: MantleState = MantleState.IDLE
var _time: float = 0.0
var _start: Vector3
var _target: Vector3
var _fade: GXDKEffectFade
# Handhold the last mantle climbed from (fork issue #101).
var _last_handhold: Node3D = null
# The ledge last reported as blocked, so mantle_blocked is emitted once per attempt.
var _blocked_target: Variant = null
# Pickups and camera under the body, found again only when a node enters or leaves it
var _watcher := GXDKSubtreeWatcher.new()
var _cache_dirty: bool = true
var _pickups: Array[GXDKPickup] = []
var _camera: XRCamera3D
# Ledge ray, the body it excludes and its reused result (Godot 4.8, no Dictionary per frame).
var _ledge_ray := PhysicsRayQueryParameters3D.new()
var _ledge_ray_body := RID()
var _ledge_hit := PhysicsIntersectRayResult3D.new()
#endregion


#region Public functions
## Returns true while the mantle moves the player.
func is_mantling() -> bool:
	return _state != MantleState.IDLE


## Returns the position the player would land on (its feet) when climbing with
## [param pickup], or null if there is no ledge next to that hand. It does not check that the
## body fits.
func find_ledge(pickup: GXDKPickup) -> Variant:
	if not _character_body or not pickup or not pickup.is_climbing():
		return null
	var held := pickup.get_picked_up()
	if not held or not _surface_allows(held):
		return null

	var up: Vector3 = _character_body.global_basis.y
	var hand: Vector3 = pickup.global_position
	var dir: Vector3 = hand - _character_body.global_position
	dir -= up * dir.dot(up)
	if dir.length_squared() < 0.0001:
		dir = -_character_body.global_basis.z
	dir = dir.normalized()

	var space := _character_body.get_world_3d().direct_space_state
	_ledge_ray.from = hand + dir * ledge_depth + up * max_ledge_above_hand
	_ledge_ray.to = hand + dir * ledge_depth - up * max_ledge_below_hand
	_ledge_ray.collision_mask = _character_body.collision_mask
	var body_rid := _character_body.get_rid()
	if body_rid != _ledge_ray_body:
		_ledge_ray_body = body_rid
		_ledge_ray.exclude = [body_rid]
	if not space.intersect_ray_into(_ledge_ray, _ledge_hit):
		return null
	if _ledge_hit.normal.angle_to(up) > _character_body.floor_max_angle:
		return null
	return _ledge_hit.position


## Returns the handhold the last mantle climbed from (the body a climbing [GXDKPickup] held when
## it started), or null if none. It is set when the mantle starts and kept until the next one, so
## it can be read on [signal mantle_started] and [signal mantle_finished].
func get_last_handhold() -> Node3D:
	return _last_handhold if is_instance_valid(_last_handhold) else null


## Moves the player on top of [param target] (the position of its feet) if the body fits there.
## Returns false if it does not fit or a mantle is already running. [param handhold] is what
## [method get_last_handhold] returns afterwards; if null, the handhold of the first hand that
## climbs now.
func mantle_to(target: Vector3, handhold: Node3D = null) -> bool:
	if is_mantling() or not _character_body:
		return false
	var at := Transform3D(_character_body.global_basis, target)
	if GXDK.check_body_collision(_character_body, at):
		if _blocked_target == null or (_blocked_target as Vector3).distance_to(target) > 0.1:
			_blocked_target = target
			mantle_blocked.emit(target)
		return false

	_blocked_target = null
	if not handhold:
		for pickup in _climbing_pickups():
			handhold = pickup.get_picked_up()
			if handhold:
				break
	_last_handhold = handhold
	_start = _character_body.global_position
	_target = target
	_time = 0.0
	take_control()
	_let_go()
	_state = MantleState.FADE_OUT if mode == Mode.FADE else MantleState.MOVE
	# Watches for a pause while it runs (see _physics_process()).
	set_physics_process(true)
	mantle_started.emit(target)
	return true
#endregion


#region Private functions
# Mantle has a high priority by default: climbing, teleport and walking pause while it acts.
func _init() -> void:
	priority = 30


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := super()
	var body := GXDK.get_character_body(self)
	if body and get_parent() == body:
		for child in body.get_children():
			if child is GXDKRaycastBody and child.get_index() > get_index():
				warnings.append("Place this node after GXDKRaycastBody among the body's children")
	return warnings


func _enter_tree() -> void:
	super()
	_cache_dirty = true
	if not Engine.is_editor_hint() and _character_body:
		if not _watcher.changed.is_connected(_on_subtree_changed):
			_watcher.changed.connect(_on_subtree_changed)
		_watcher.watch(_character_body)


func _ready() -> void:
	set_physics_process(false)


func _exit_tree() -> void:
	if _fade:
		_fade.fade = 0.0
	_state = MantleState.IDLE
	set_physics_process(false)
	_watcher.unwatch()
	_cache_dirty = true
	_pickups.clear()
	_camera = null
	super()


# Only while mantling: the handler does not call a paused provider, so a mantle paused in the
# middle would leave the fade half way and the player hanging. It finishes it instead.
func _physics_process(_delta: float) -> void:
	if not is_mantling():
		set_physics_process(false)
		return
	if not enabled or not _character_body or not _locomotion_handler or is_paused():
		if _state != MantleState.FADE_IN and _character_body:
			_character_body.global_position = _target
			_character_body.velocity = Vector3()
		_finish()


func _process_locomotion(delta: float) -> void:
	# GXDK Advance (P64): time is stopped, and the velocity below divides by delta.
	if delta <= 0.0:
		return

	if not enabled or not _character_body or not _locomotion_handler:
		return

	if _state == MantleState.IDLE:
		_check_climbing()
		return

	_time += delta
	match _state:
		MantleState.FADE_OUT:
			_set_fade(_time / maxf(fade_duration, 0.001))
			_hold_still(delta)
			if _time >= fade_duration:
				_character_body.global_position = _target
				_character_body.velocity = Vector3()
				_state = MantleState.FADE_IN
				_time = 0.0
		MantleState.FADE_IN:
			_set_fade(1.0 - _time / maxf(fade_duration, 0.001))
			if _time >= fade_duration:
				_finish()
		MantleState.MOVE:
			var t := clampf(_time / move_duration, 0.0, 1.0)
			var wanted := _path(t)
			if t >= 1.0:
				_character_body.global_position = _target
				_character_body.velocity = Vector3()
				_finish()
			else:
				# The handler adds gravity after us: compensate it.
				_character_body.velocity = (wanted - _character_body.global_position) / delta \
					- _character_body.get_gravity() * delta


# Looks for a ledge next to the climbing hands and starts the mantle when the head is high enough.
func _check_climbing() -> void:
	var active := _locomotion_handler.get_active_provider()
	if not active is GXDKPickup:
		_blocked_target = null
		return

	var head := _head_position()
	var up: Vector3 = _character_body.global_basis.y
	for pickup in _climbing_pickups():
		var target: Variant = find_ledge(pickup)
		if target == null:
			continue
		if (head - (target as Vector3)).dot(up) < head_above_ledge:
			continue
		if mantle_to(target, pickup.get_picked_up()):
			return


func _climbing_pickups() -> Array[GXDKPickup]:
	_update_cache()
	var result: Array[GXDKPickup] = []
	for pickup in _pickups:
		if is_instance_valid(pickup) and pickup.is_climbing():
			result.append(pickup)
	return result


func _on_subtree_changed(_node: Node) -> void:
	_cache_dirty = true


func _update_cache() -> void:
	if not _cache_dirty:
		return
	_cache_dirty = false
	_pickups.clear()
	_camera = null
	if not _character_body:
		return
	for node in _character_body.find_children("*", "GXDKPickup", true, false):
		_pickups.append(node as GXDKPickup)
	for node in _character_body.find_children("*", "XRCamera3D", true, false):
		_camera = node as XRCamera3D
		break


func _surface_allows(body: Node) -> bool:
	if exclude_group != &"" and body.is_in_group(exclude_group):
		return false
	if require_group != &"" and not body.is_in_group(require_group):
		return false
	return true


func _head_position() -> Vector3:
	_update_cache()
	if is_instance_valid(_camera):
		return _camera.global_position
	return _character_body.global_position + _character_body.global_basis.y * 1.6


# Path of the smooth move: up to the ledge's height first, then forwards onto it.
func _path(t: float) -> Vector3:
	var up: Vector3 = _character_body.global_basis.y
	var rise: float = maxf((_target - _start).dot(up), 0.0) + 0.05
	var high: Vector3 = _start + up * rise
	if t < 0.5:
		return _start.lerp(high, t * 2.0)
	var over: Vector3 = _target + up * 0.05
	return high.lerp(over, (t - 0.5) * 2.0)


func _hold_still(delta: float) -> void:
	_character_body.velocity = -_character_body.get_gravity() * delta


func _let_go() -> void:
	for pickup in _climbing_pickups():
		pickup.drop_held_object()


func _set_fade(value: float) -> void:
	if not _fade:
		_fade = GXDKEffectFade.new()
		_fade.layers = fade_layers
		add_child(_fade, false, Node.INTERNAL_MODE_BACK)
	_fade.fade = clampf(value, 0.0, 1.0)


func _finish() -> void:
	if _fade:
		_fade.fade = 0.0
	_state = MantleState.IDLE
	set_physics_process(false)
	release_control()
	mantle_finished.emit(_target)
#endregion
