#-------------------------------------------------------------------------------
# gxdk_locomotion_handler.gd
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
class_name GXDKLocomotionHandler
extends Node3D

## GXDKLocomotionHandler handles the players controller-based movement and
## applies this movement.
##
## Locomotion itself is handled by child nodes, for this _process_locomotion
## is called on child and sibling nodes before processing our move_and_slide.
##
## This object should be a child of a CharacterBody3D node.
## You should not implement your own physics handling on the parent.
##
## One movement at a time (GXDK Advance): a node can take control with
## [method request_control] and a priority; while it has it, the
## [GXDKMovementProvider]s with a lower priority (and climbing with a
## [GXDKPickup]) pause. Climbing and teleporting take control by themselves
## ([member climb_priority], [member teleport_priority]), and
## [member locomotion_enabled] pauses every provider at once.
##
## Holding the body (GXDK Advance, P55): with [member body_locked] or
## [method hold_body] the handler leaves the body where the game puts it (a
## seat, a cutscene): no drag, gravity, alignment, providers or
## [method CharacterBody3D.move_and_slide], [GXDKRaycastBody] does not lift it,
## [GXDKPhysicalMovementHandler] does not move it under the head and a
## [GXDKTeleport] does not aim. The head still moves freely around it.

#region Signals
## Emitted when the node that has control of the locomotion changes (null when
## nobody has it).
signal active_provider_changed(provider : Node)

## Emitted when [member locomotion_enabled] changes.
signal locomotion_enabled_changed(enabled : bool)

## GXDK Advance (P55): emitted when the body starts or stops being held
## ([method is_body_held]).
signal body_held_changed(held : bool)
#endregion

#region Export variables
## Off, no [GXDKMovementProvider] moves the player (a menu is open, a
## cutscene): gravity, drag and [GXDKRaycastBody] keep working, and a hand that
## holds a handhold keeps holding the player.
@export var locomotion_enabled : bool = true:
	set(value):
		if locomotion_enabled == value:
			return
		locomotion_enabled = value
		locomotion_enabled_changed.emit(locomotion_enabled)

## GXDK Advance (P55): on, the body stays where the game puts it: no drag,
## gravity, alignment, [GXDKMovementProvider] (not even [GXDKRaycastBody]) or
## [method CharacterBody3D.move_and_slide], and [GXDKPhysicalMovementHandler]
## does not move it under the head. Several nodes can hold it at once with
## [method hold_body] instead.
@export var body_locked : bool = false:
	set(value):
		if body_locked == value:
			return
		var was_held : bool = is_body_held()
		body_locked = value
		_notify_body_held(was_held)

@export_group("Collisions", "collision_")

## Lets the player push rigid bodies
@export var collision_push_rigid_bodies: bool = true

## If push_rigid_bodies is enabled, provides a strength factor for the impulse
@export var collision_push_strength_factor: float = 1.0

@export_group("Physics")

## Effects how quickly we stop if we're on a floor and have no additional input
@export_range(0.01, 0.90, 0.01) var drag_factor: float = 0.1

## Align our body with gravity?
@export var align_body_with_gravity: bool = true

## Rotation factor to apply when trying to align body with gravity
@export var upright_factor: float = 10.0

## GXDK Advance (P27): the body's [member CharacterBody3D.up_direction] follows
## gravity, so [method CharacterBody3D.move_and_slide] finds floors, walls and
## slopes on a wall or a planet too. With gravity towards -Y it stays
## [constant Vector3.UP].
@export var up_direction_follows_gravity: bool = true

@export_group("Control")

## Climbing with a [GXDKPickup] (holding a static handhold) takes control with
## [member climb_priority]: the providers with a lower priority pause.
@export var climb_takes_control : bool = true

## Priority of climbing. Climbing also pauses while a node with a higher
## priority has control (for example a mantle).
@export var climb_priority : int = 10

## Aiming and fading a [GXDKTeleport] takes control with
## [member teleport_priority].
@export var teleport_takes_control : bool = true

## Priority of a teleport.
@export var teleport_priority : int = 20
#endregion

#region Private variables
# Character body node
var _character_body: CharacterBody3D

# Callbacks for on floor checks
var _on_floor_callbacks: Array[Callable]

# Callbacks for getting floor friction
var _floor_friction_callbacks: Array[Callable]

# Nodes with _process_locomotion under our character body, in call order
var _locomotion_nodes: Array[Node]

# The list above must be rebuilt
var _locomotion_nodes_dirty: bool = true

# Nodes that requested control, with their priority (in request order)
var _control_requests: Dictionary[Node, int]

# Node that has control right now
var _active_provider: Node

# Tells us when a node enters or leaves our character body
var _body_watcher := GXDKSubtreeWatcher.new()

# GXDK Advance (P55): nodes that hold the body (hold_body())
var _body_holders : Array[Node] = []
#endregion

#region Public functions
## Returns the locomotion handler for this character body (null if none).
## GXDK Advance (P56): [param for_node] can also be any node below the body.
static func get_locomotion_handler(for_node: Node) -> GXDKLocomotionHandler:
	# Locomotion handler is only for character bodies
	var body : Node = for_node
	while body and not body is CharacterBody3D:
		body = body.get_parent()
	if not body:
		return null

	var handlers: Array[Node] = body.find_children("*", "GXDKLocomotionHandler", false)
	if not handlers.is_empty():
		# There should be only 1!
		return handlers[0]

	return null


## Register an on floor callback
func register_on_floor_callback(callback: Callable) -> void:
	if not _on_floor_callbacks.has(callback):
		_on_floor_callbacks.push_back(callback)


## Unregister an on floor callback
func unregister_on_floor_callback(callback: Callable) -> void:
	if _on_floor_callbacks.has(callback):
		_on_floor_callbacks.erase(callback)


## Register an floor friction callback
func register_floor_friction_callback(callback: Callable) -> void:
	if not _floor_friction_callbacks.has(callback):
		_floor_friction_callbacks.push_back(callback)


## Unregister an floor friction callback
func unregister_floor_friction_callback(callback: Callable) -> void:
	if _floor_friction_callbacks.has(callback):
		_floor_friction_callbacks.erase(callback)


## Returns whether our character is on the floor.
## We may not be able to rely on CharacterBody3D.is_on_floor.
func is_on_floor() -> bool:
	for callback in _on_floor_callbacks:
		if callback.call():
			return true

	if not _character_body:
		return false

	return _character_body.is_on_floor()


## Returns our floor friction
func get_floor_friction() -> float:
	var has_floor_friction: bool = false
	var total_floor_friction: float = 0.0

	# It's likely we only have one callback but...
	for callback in _floor_friction_callbacks:
		has_floor_friction = true
		total_floor_friction += callback.call()

	if has_floor_friction:
		return total_floor_friction

	# No callback, assume full friction
	return 1.0


## Takes control of the locomotion for [param who] with [param priority]:
## while it is the highest priority request, the [GXDKMovementProvider]s with a
## lower priority pause. Call [method release_control] when done.
func request_control(who : Node, priority : int = 0) -> void:
	if not who:
		return
	if _control_requests.has(who) and _control_requests[who] == priority:
		return
	_control_requests[who] = priority
	_update_active_provider()


## Releases the control requested by [param who].
func release_control(who : Node) -> void:
	if _control_requests.erase(who):
		_update_active_provider()


## Returns true if [param who] has requested control (even if another node with
## a higher priority has it now).
func is_requesting_control(who : Node) -> bool:
	return _control_requests.has(who)


## Returns the node that has control of the locomotion, or null.
func get_active_provider() -> Node:
	return _active_provider


## Returns the priority of the node that has control (the lowest int if nobody
## has it).
func get_active_priority() -> int:
	if _active_provider and _control_requests.has(_active_provider):
		return _control_requests[_active_provider]
	return -9223372036854775807


## GXDK Advance (P55): [param who] holds the body (see [member body_locked]) until
## [method release_body]. A node that leaves the tree stops holding it.
func hold_body(who : Node) -> void:
	if not who or _body_holders.has(who):
		return
	var was_held : bool = is_body_held()
	_body_holders.push_back(who)
	_notify_body_held(was_held)


## GXDK Advance (P55): [param who] stops holding the body.
func release_body(who : Node) -> void:
	if not _body_holders.has(who):
		return
	var was_held : bool = is_body_held()
	_body_holders.erase(who)
	_notify_body_held(was_held)


## GXDK Advance (P55): true while the body is held: [member body_locked], or a
## node called [method hold_body].
func is_body_held() -> bool:
	if body_locked:
		return true
	for i in range(_body_holders.size() - 1, -1, -1):
		var who : Node = _body_holders[i]
		if not is_instance_valid(who) or not who.is_inside_tree():
			_body_holders.remove_at(i)
	return not _body_holders.is_empty()


## Returns true if [param provider] pauses right now: locomotion disabled, or
## another node with a higher priority has control.
## GXDK Advance (P55): every provider pauses while the body is held.
func is_provider_paused(provider : GXDKMovementProvider) -> bool:
	if is_body_held():
		return true
	if not provider.pauses_for_others:
		return false
	if not locomotion_enabled:
		return true
	return _active_provider != null and _active_provider != provider \
		and provider.priority < get_active_priority()
#endregion

#region Private functions
# GXDK Advance (P55): emits body_held_changed if holding changed.
func _notify_body_held(was_held : bool) -> void:
	var held : bool = is_body_held()
	if held != was_held:
		if held and _character_body:
			_character_body.velocity = Vector3.ZERO
		body_held_changed.emit(held)


# Verifies our input movement handler has a valid configuration.
func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()

	# Check if parent is of the correct type
	var parent = get_parent()
	if not parent or not parent is CharacterBody3D:
		warnings.append("Parent node must be an CharacterBody3D node")

	# Return warnings
	return warnings


# Check if we're colliding with rigid bodies and exert a collision force on those.
func _push_rigid_bodies() -> void:
	# Check if we collided with rigid bodies and apply impulses to them to move them out of the way
	if collision_push_rigid_bodies:
		for idx in range(_character_body.get_slide_collision_count()):
			var with = _character_body.get_slide_collision(idx)
			var obj = with.get_collider()

			if obj is RigidBody3D:
				var rb: RigidBody3D = obj

				# Get our relative impact velocity
				var impact_velocity = _character_body.velocity - rb.linear_velocity

				# Determine the strength of the impulse we're about to give
				var strength = impact_velocity.dot(-with.get_normal(0)) * collision_push_strength_factor

				# Our impulse is applied in the opposite direction
				# of the normal of the surface we're hitting
				var impulse = -with.get_normal(0) * strength

				# Determine the location at which we're hitting in the object local space
				# but in global orientation
				var pos = with.get_position(0) - rb.global_transform.origin

				# And apply the impulse
				rb.apply_impulse(impulse, pos)


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	if Engine.is_editor_hint():
		return

	process_physics_priority = -92

	# Get the Character body
	var parent = get_parent()
	if parent and parent is CharacterBody3D:
		_character_body = parent


# Called when the node enters the scene tree.
func _enter_tree() -> void:
	if Engine.is_editor_hint():
		return

	# Rebuild our list of locomotion nodes when our character body changes
	# (only nodes below it, not every node added to the game)
	_locomotion_nodes_dirty = true
	if not _body_watcher.changed.is_connected(_on_tree_node_changed):
		_body_watcher.changed.connect(_on_tree_node_changed)
	_body_watcher.watch(get_parent() as CharacterBody3D)


# Called when the node leaves the scene tree.
func _exit_tree() -> void:
	if Engine.is_editor_hint():
		return

	_body_watcher.unwatch()
	_locomotion_nodes_dirty = true


# Marks our locomotion node list for rebuilding (a node entered or left our body).
func _on_tree_node_changed(_node : Node) -> void:
	_locomotion_nodes_dirty = true


# Collects the nodes with _process_locomotion in the order propagate_call used
# (children first, then the node itself).
func _collect_locomotion_nodes(node : Node) -> void:
	for child in node.get_children(true):
		_collect_locomotion_nodes(child)
	if node.has_method(&"_process_locomotion"):
		_locomotion_nodes.push_back(node)
	if node is GXDKTeleport and not node.teleport_started.is_connected(_on_teleport_started):
		node.teleport_started.connect(_on_teleport_started.bind(node))
		node.teleport_cancelled.connect(_on_teleport_ended.bind(node))
		node.teleport_done.connect(_on_teleport_ended.bind(node))


# Rebuilds our locomotion node list and forgets the requests of nodes that left.
func _rebuild_locomotion_nodes() -> void:
	_locomotion_nodes.clear()
	_collect_locomotion_nodes(_character_body)
	_locomotion_nodes_dirty = false

	var changed : bool = false
	for who in _control_requests.keys():
		if not is_instance_valid(who) or not who.is_inside_tree():
			_control_requests.erase(who)
			changed = true
	if changed:
		_update_active_provider()


# Finds the node with the highest priority request (the first one on a tie).
func _update_active_provider() -> void:
	var active : Node = null
	var best : int = 0
	for who in _control_requests:
		if not is_instance_valid(who):
			continue
		if not active or _control_requests[who] > best:
			active = who
			best = _control_requests[who]

	if active != _active_provider:
		_active_provider = active
		active_provider_changed.emit(_active_provider)


# Calls _process_locomotion on our nodes, skipping the ones that pause.
func _process_locomotion_nodes(delta : float) -> void:
	if _locomotion_nodes_dirty:
		_rebuild_locomotion_nodes()

	# Climbing takes control (or releases it)
	for node in _locomotion_nodes:
		if node is GXDKPickup and is_instance_valid(node):
			if climb_takes_control and node.is_climbing():
				request_control(node, climb_priority)
			elif _control_requests.has(node):
				release_control(node)

	var active_priority : int = get_active_priority()
	for node in _locomotion_nodes:
		if not is_instance_valid(node) or not node.is_inside_tree():
			continue
		if node is GXDKMovementProvider:
			if is_provider_paused(node):
				continue
		elif node is GXDKPickup:
			if _active_provider and _active_provider != node and climb_priority < active_priority:
				continue
		node._process_locomotion(delta)


func _on_teleport_started(teleport : GXDKTeleport) -> void:
	if teleport_takes_control:
		request_control(teleport, teleport_priority)


func _on_teleport_ended(teleport : GXDKTeleport) -> void:
	release_control(teleport)


# Called every physics frame
func _physics_process(delta) -> void:
	# Do not run if in the editor
	if Engine.is_editor_hint():
		set_process(false)
		return

	# Check for our character body
	if not _character_body:
		set_process(false)
		return

	# GXDK Advance (P55): a held body stays where the game puts it.
	if is_body_held():
		_character_body.velocity = Vector3.ZERO
		return

	# GXDK Advance (P64): while time is stopped there is no movement to make; the providers keep
	# their velocity, without dividing by a delta of 0.
	if delta <= 0.0:
		return

	var body_state: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(_character_body.get_rid())
	var up = -body_state.total_gravity.normalized()

	# Q: set _character_body.up_vector to up? Seems like a good choice?
	# GXDK Advance (P27): yes, while there is gravity.
	if up_direction_follows_gravity and up.length_squared() > 0.5:
		_character_body.up_direction = up

	# Align body with gravity
	if align_body_with_gravity:
		var body_up: Vector3 = _character_body.global_basis.y
		var cross: Vector3 = body_up.cross(up).normalized()
		var angle: float = acos(body_up.dot(up))
		# GXDK Advance (P27): gravity upside down has no cross product: turn over
		# around the body's X axis.
		if cross.length() == 0.0 and body_up.dot(up) < -0.5:
			cross = _character_body.global_basis.x.normalized()
			angle = PI

		if cross.length() > 0.0 and abs(angle) > 0.0:
			# We don't have an angular velocity here so I guess we'll just apply it...
			_character_body.global_basis = Basis(cross, angle * delta * upright_factor) * _character_body.global_basis

	# Apply floor friction
	var floor_friction : float = get_floor_friction()
	if floor_friction > 0.0:
		var local_velocity = _character_body.global_basis.inverse() * _character_body.velocity

		# Apply drag (note 60.0 assume 60 fps reference value
		var factor : float = 1.0 - clamp(floor_friction * 60.0 * delta * drag_factor, 0.0, 1.0)
		local_velocity *= Vector3(factor, 1.0, factor)

		_character_body.velocity = _character_body.global_basis * local_velocity

	# Request locomotion input (GXDK Advance: skipping the providers that pause)
	_process_locomotion_nodes(delta)

	# Apply environmental gravity
	_character_body.velocity += _character_body.get_gravity() * delta

	_character_body.move_and_slide()

	_push_rigid_bodies()
#endregion
