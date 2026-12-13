#-------------------------------------------------------------------------------
# gxdk_hand_focus.gd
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
class_name GXDKHandFocus
extends Node

## Gives each hand one interaction function at a time.
##
## A child of a [GXDKCollisionHand] or of an [XRController3D], one per hand. It finds the
## functions below that hand ([GXDKPickup], [GXDKTeleport], [GXDKFingertipTouch], [GXDKPointer]
## and [GXDKLongReach]) and switches their [code]enabled[/code] so that they do not act
## together:[br]
## - a function that is [b]busy[/b] (the pickup holds something, the teleport is aiming or fading,
##   the pointer or the fingertip presses on a target, the fingertip pushes a [GXDKPressButton])
##   owns the hand: every other function of
##   that hand is off until it finishes. So while the hand holds something, the pointer, the
##   fingertip and the teleport are off, and the trigger only reaches the held object
##   ([GXDKHeldAction]);[br]
## - otherwise, a function that is [b]ready[/b] (the pickup has something within reach, the
##   pointer aims at something pointable, the fingertip is within its
##   [member GXDKFingertipTouch.hover_distance] in front of a panel or over a [GXDKPressButton],
##   the long reach aims at a reachable body)
##   takes the focus: the functions after it in [member order] are off, the ones before it can
##   still take over. By default the fingertip comes before the pickup: with the finger over a
##   panel or a button the pickup is off (pressing a switch next to a door handle does not grab the
##   handle), and a grabbable nearby no longer turns the fingertip off. Reaching for a grabbable
##   hides the laser, and touching a panel with the finger turns off the ray of that hand;[br]
## - with [member laser_on_target_only], the [GXDKPointer]'s laser only shows while it aims at
##   something pointable (a collider with [code]_xr_pointer_input[/code], like a
##   [GXDKUI2Din3D]).[br][br]
## [method lock_to] keeps the hand on one function (a menu that only takes the pointer) until
## [method unlock]; the other functions are off, and a held object is dropped.[br][br]
## [b]Game functions[/b] ([constant CUSTOM]): any node below the hand in the group
## [constant CUSTOM_GROUP] with an [code]enabled[/code] property (a weapon mode, a tool, a radial
## hand menu) takes part too, in the place of [constant CUSTOM] in [member order]. It says what it
## is doing with the optional methods [code]_xr_focus_busy() -> bool[/code] and
## [code]_xr_focus_ready() -> bool[/code]; while one is busy the other game functions of that hand
## are off as well. [method get_focus_node] tells which one has the focus.[br][br]
## The game can still switch the functions' [code]enabled[/code] itself: the node notices the
## change and keeps it as what the game wants, turning a function on only when the game wants it
## on. A re-enabled pointer waits until its [member GXDKPointer.press_action] is released, so a
## press that started on something else never clicks.

## Emitted when the function that has the focus of this hand changes.
signal focus_changed(function: Function)

## The interaction functions of a hand.
enum Function {
	NONE, ## No function (no focus, or no lock).
	GRAB, ## The [GXDKPickup].
	TELEPORT, ## The [GXDKTeleport].
	TOUCH, ## The [GXDKFingertipTouch].
	POINTER, ## The [GXDKPointer] (not the fingertip).
	CUSTOM, ## The game's functions: nodes in [constant CUSTOM_GROUP].
	LONG_REACH, ## The [GXDKLongReach]. While it pulls a body, the [GXDKPickup] stays on to grab it.
}

## What a function is doing, for the focus.
enum FocusState {
	IDLE, ## Nothing.
	READY, ## About to act: something within reach, a target under the ray or the fingertip.
	BUSY, ## Acting: holding, aiming the teleport, pressing.
}

## Group of the game's own hand functions ([constant Function.CUSTOM]).
const CUSTOM_GROUP := &"gxdk_hand_function"

# The states that take the focus, first wins.
const _FOCUS_RANK: Array[FocusState] = [FocusState.BUSY, FocusState.READY]

# Every GXDKHandFocus in the tree.
static var _instances: Array[GXDKHandFocus] = []

## If disabled, every function goes back to what the game wants and the laser shows as configured.
@export var enabled: bool = true:
	set(value):
		enabled = value
		if not enabled:
			_restore()

## Priority of the functions, first wins. A ready function turns off the ones after it; functions
## left out of the list are not touched. [constant TOUCH] goes before [constant GRAB] by default
## (fork issue #53): the fingertip is only ready a few centimetres in front of a panel or a button,
## while the pickup is ready with anything grabbable within its
## [member GXDKPickup.detection_radius].
@export var order: Array[Function] = [
	Function.TELEPORT, Function.TOUCH, Function.GRAB, Function.LONG_REACH, Function.CUSTOM,
	Function.POINTER]

## The [GXDKPointer]'s laser only shows while it aims at something pointable.
@export var laser_on_target_only: bool = true:
	set(value):
		laser_on_target_only = value
		if not laser_on_target_only and is_inside_tree():
			_set_laser(false, true)

# Function -> node (built-in functions).
var _nodes: Dictionary = {}
# The game's functions (CUSTOM_GROUP) below the hand, in tree order.
var _customs: Array[Node] = []
# The game function with the focus (busy or ready), or null.
var _custom_focus: Node
# Node -> what the game wants for its enabled.
var _wanted: Dictionary = {}
# Node -> the enabled we wrote last.
var _written: Dictionary = {}
var _wanted_laser: bool = true
var _written_laser: bool = true
var _focus: Function = Function.NONE
var _lock: Function = Function.NONE
var _teleporting: bool = false
var _pointer_busy: bool = false
# The pointer waits for its press action to be released before it is enabled again.
var _pointer_waits: bool = false
var _dirty: bool = true
var _ray := PhysicsRayQueryParameters3D.new()
# Reused result of _ray (Godot 4.8, no Dictionary per frame).
var _ray_hit := PhysicsIntersectRayResult3D.new()
# The pointer the ray's exclusion (its hand) was set for: looked up again only when it changes.
var _ray_pointer: GXDKPointer
var _ray_hand: CollisionObject3D
# The state of each function in this frame, by Function (IDLE if it has no node).
var _states := PackedInt32Array()


## Every [GXDKHandFocus] in the tree (to lock both hands for a menu, for example).
static func get_all() -> Array[GXDKHandFocus]:
	return _instances


## The function that has the focus of this hand ([constant NONE] if none).
func get_focus() -> Function:
	return _focus


## The node of [param function] on this hand, or null. For [constant CUSTOM], the game function
## with the focus, or else the first one.
func get_function_node(function: Function) -> Node:
	_scan_if_needed()
	if function == Function.CUSTOM:
		if is_instance_valid(_custom_focus):
			return _custom_focus
		return _customs[0] if not _customs.is_empty() else null
	var node: Node = _nodes.get(function)
	return node if is_instance_valid(node) else null


## The node with the focus of this hand (for [constant CUSTOM], which game function), or null.
func get_focus_node() -> Node:
	return get_function_node(_focus) if _focus != Function.NONE else null


## The game's functions found below this hand ([constant CUSTOM_GROUP]).
func get_custom_functions() -> Array[Node]:
	_scan_if_needed()
	return _customs.duplicate()


## Keeps the hand on [param function] only (the others are off) until [method unlock].
## [constant NONE] is the same as [method unlock].
func lock_to(function: Function) -> void:
	_lock = function
	if is_inside_tree() and enabled:
		_update()


## Frees the hand after [method lock_to].
func unlock() -> void:
	lock_to(Function.NONE)


## The function this hand is locked to ([constant NONE] if it is free).
func get_lock() -> Function:
	return _lock


## Finds the hand's functions again (for functions added below a child of the hand).
func refresh() -> void:
	_dirty = true


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	var parent := get_parent()
	if not parent is GXDKCollisionHand and not parent is XRController3D:
		warnings.push_back("This node must be a child of a GXDKCollisionHand or an XRController3D.")
	return warnings


func _enter_tree() -> void:
	if Engine.is_editor_hint():
		return
	if not _instances.has(self):
		_instances.push_back(self)
	var parent := get_parent()
	parent.child_entered_tree.connect(_on_hand_children_changed)
	parent.child_exiting_tree.connect(_on_hand_children_changed)
	_dirty = true


func _ready() -> void:
	set_process(not Engine.is_editor_hint())


func _exit_tree() -> void:
	if Engine.is_editor_hint():
		return
	_restore()
	_forget()
	_instances.erase(self)
	var parent := get_parent()
	parent.child_entered_tree.disconnect(_on_hand_children_changed)
	parent.child_exiting_tree.disconnect(_on_hand_children_changed)


func _process(_delta: float) -> void:
	if enabled:
		_update()


func _update() -> void:
	_scan_if_needed()
	_adopt_game_changes()
	# No Dictionary or keys() Array per frame: the states go in a table by Function.
	if _states.size() != Function.size():
		_states.resize(Function.size())
	_states.fill(FocusState.IDLE)
	for function: Function in _nodes:
		_states[function] = _state_of(function)
	if not _customs.is_empty():
		_states[Function.CUSTOM] = _custom_state()
	var focus := _choose_focus()
	for function: Function in _nodes:
		# Functions left out of the order are only touched by a lock.
		var managed := _lock != Function.NONE or order.has(function)
		_set_enabled(function, not managed or _allowed(function, focus))
	var custom_managed := _lock != Function.NONE or order.has(Function.CUSTOM)
	var custom_allowed := _allowed(Function.CUSTOM, focus)
	var custom_busy: bool = _states[Function.CUSTOM] == FocusState.BUSY
	for node in _customs:
		var allowed := custom_allowed and (not custom_busy or node == _custom_focus)
		_write_enabled(node, _wanted[node] and (not custom_managed or allowed))
	if _has(Function.POINTER) and laser_on_target_only:
		_set_laser(_states[Function.POINTER] != FocusState.IDLE)
	if focus != _focus:
		_focus = focus
		focus_changed.emit(_focus)


func _choose_focus() -> Function:
	if _lock != Function.NONE:
		return _lock if _has(_lock) else Function.NONE
	# A busy function keeps the hand until it finishes.
	if _states[_focus] == FocusState.BUSY:
		return _focus
	for wanted_state: FocusState in _FOCUS_RANK:
		for function: Function in order:
			if _states[function] == wanted_state:
				return function
	return Function.NONE


func _allowed(function: Function, focus: Function) -> bool:
	if _lock != Function.NONE:
		return function == _lock
	if focus == Function.NONE or function == focus:
		return true
	if function == Function.GRAB and focus == Function.LONG_REACH \
			and _nodes[focus].get_mode() == GXDKReachable.Mode.PULL:
		# The pulled body ends in the pickup.
		return true
	if _states[focus] == FocusState.BUSY:
		return false
	return order.find(function) < order.find(focus)


func _state_of(function: Function) -> FocusState:
	var node: Node = _nodes[function]
	if not node.enabled:
		return FocusState.IDLE
	var busy := false
	var ready := false
	match function:
		Function.GRAB:
			busy = node.has_picked_up()
			ready = node.get_closest_body() != null
		Function.TELEPORT:
			busy = _teleporting
		Function.TOUCH:
			busy = node.is_touch_pressed() or GXDKPressButton.get_button_pushed_by(node) != null
			ready = (node.get_touching() != null
				or GXDKPressButton.get_button_under(node, node.hover_distance) != null)
		Function.POINTER:
			ready = _pointer_target(node) != null
			# Busy from a press that starts on a target until it is released.
			_pointer_busy = _pointer_pressed(node, _pointer_busy) and (_pointer_busy or ready)
			busy = _pointer_busy
		Function.LONG_REACH:
			busy = node.is_reaching()
			ready = node.get_candidate() != null
	if busy:
		return FocusState.BUSY
	return FocusState.READY if ready else FocusState.IDLE


# The state of the game functions together: the first busy one, or else the first ready one, has
# the focus among them.
func _custom_state() -> FocusState:
	_custom_focus = null
	var state := FocusState.IDLE
	for node in _customs:
		if not node.enabled:
			continue
		if node.has_method("_xr_focus_busy") and node.call("_xr_focus_busy"):
			_custom_focus = node
			return FocusState.BUSY
		var ready: bool = node.has_method("_xr_focus_ready") and node.call("_xr_focus_ready")
		if state == FocusState.IDLE and ready:
			_custom_focus = node
			state = FocusState.READY
	return state


func _write_enabled(node: Node, value: bool) -> void:
	_written[node] = value
	if node.enabled != value:
		node.enabled = value


func _set_enabled(function: Function, allowed: bool) -> void:
	var node: Node = _nodes[function]
	var value: bool = _wanted[node] and allowed
	if function == Function.POINTER:
		if not node.enabled and value and _pointer_pressed(node, false):
			_pointer_waits = true
		if _pointer_waits:
			_pointer_waits = value and _pointer_pressed(node, true)
			if _pointer_waits:
				value = false
		if not value:
			_pointer_busy = false
	_written[node] = value
	if node.enabled != value:
		node.enabled = value


# Keeps the enabled the game set since the last frame as what it wants.
func _adopt_game_changes() -> void:
	for node: Variant in _wanted:
		if is_instance_valid(node) and node.enabled != _written[node]:
			_wanted[node] = node.enabled
			_written[node] = node.enabled
	var pointer: Variant = _nodes.get(Function.POINTER)
	if is_instance_valid(pointer) and pointer.show_laser != _written_laser:
		_wanted_laser = pointer.show_laser
		_written_laser = pointer.show_laser


func _set_laser(on_target: bool, force_wanted: bool = false) -> void:
	var pointer: Variant = _nodes.get(Function.POINTER)
	if not is_instance_valid(pointer):
		return
	var value := _wanted_laser and (on_target or force_wanted)
	_written_laser = value
	if pointer.show_laser != value:
		pointer.show_laser = value


# What the pointer aims at, if it can receive pointer events.
func _pointer_target(pointer: GXDKPointer) -> Object:
	if not pointer.is_inside_tree():
		return null
	var from := pointer.global_position
	_ray.from = from
	_ray.to = from + pointer.global_basis * Vector3(0.0, 0.0, -pointer.cast_distance)
	_ray.collision_mask = pointer.collision_mask
	_ray.collide_with_areas = pointer.collide_with_areas
	_ray.collide_with_bodies = pointer.collide_with_bodies
	if pointer != _ray_pointer or (_ray_hand != null and not is_instance_valid(_ray_hand)):
		_ray_pointer = pointer
		_ray_hand = GXDK.get_collision_object(pointer)
		_ray.exclude = [_ray_hand.get_rid()] if _ray_hand else []
	# Its own ray, not the pointer's RayCast3D: that one does not exclude the hand, as this one
	# does, and holds the pose of the last physics step, not this frame's (KIT-47).
	if not pointer.get_world_3d().direct_space_state.intersect_ray_into(_ray, _ray_hit):
		return null
	var collider := _ray_hit.collider
	if not is_instance_valid(collider):
		return null
	return collider if collider.has_method("_xr_pointer_input") else null


# Is the pointer's press action down (with the pointer's thresholds)?
func _pointer_pressed(pointer: GXDKPointer, was_pressed: bool) -> bool:
	var input: Variant = null
	var hand := pointer.get_xr_collision_hand()
	if hand:
		input = hand.get_input(pointer.press_action)
	else:
		var controller := GXDK.get_xr_controller(pointer)
		if controller:
			input = controller.get_input(pointer.press_action)
	if input is bool:
		return input
	if input is float:
		return input > (0.3 if was_pressed else 0.7)
	return false


func _has(function: Function) -> bool:
	if function == Function.CUSTOM:
		return not _customs.is_empty()
	return is_instance_valid(_nodes.get(function))


func _scan_if_needed() -> void:
	for node: Variant in _wanted:
		if not is_instance_valid(node) or not node.is_inside_tree():
			_dirty = true
	if not _dirty or not is_inside_tree():
		return
	_dirty = false
	_ray_pointer = null
	var found := {}
	var customs: Array[Node] = []
	for node in get_parent().find_children("*", "", true, false):
		if node.is_in_group(CUSTOM_GROUP):
			if "enabled" in node:
				customs.push_back(node)
			else:
				push_warning("GXDKHandFocus: %s is in %s but has no enabled property" % [
					node.get_path(), CUSTOM_GROUP])
			continue
		var function := Function.NONE
		if node is GXDKPickup:
			function = Function.GRAB
		elif node is GXDKTeleport:
			function = Function.TELEPORT
		elif node is GXDKFingertipTouch:
			function = Function.TOUCH
		elif node is GXDKPointer:
			function = Function.POINTER
		elif node is GXDKLongReach:
			function = Function.LONG_REACH
		if function != Function.NONE and not found.has(function):
			found[function] = node
	# Give back what we no longer manage.
	for function: Function in _nodes.keys():
		var old: Variant = _nodes[function]
		if not is_instance_valid(old) or old != found.get(function):
			_release(function)
	for node: Variant in _customs:
		if not is_instance_valid(node) or not customs.has(node):
			_release_custom(node)
	for node in customs:
		if not _customs.has(node):
			_wanted[node] = node.enabled
			_written[node] = node.enabled
	_customs = customs
	for function: Function in found:
		if _nodes.get(function) == found[function]:
			continue
		var node: Node = found[function]
		_nodes[function] = node
		_wanted[node] = node.enabled
		_written[node] = node.enabled
		if function == Function.TELEPORT:
			_teleporting = false
			node.teleport_started.connect(_on_teleport_started)
			node.teleport_cancelled.connect(_on_teleport_ended)
			node.teleport_done.connect(_on_teleport_ended)
		elif function == Function.POINTER:
			_wanted_laser = node.show_laser
			_written_laser = node.show_laser


# Gives [param function]'s node back its wanted state and stops managing it.
func _release(function: Function) -> void:
	var node: Variant = _nodes.get(function)
	_nodes.erase(function)
	if not is_instance_valid(node):
		# Freed: forget it (erasing a freed key needs the same reference).
		for key: Variant in _wanted.keys():
			if not is_instance_valid(key):
				_wanted.erase(key)
				_written.erase(key)
		if function == Function.TELEPORT:
			_teleporting = false
		return
	node.enabled = _wanted.get(node, node.enabled)
	_wanted.erase(node)
	_written.erase(node)
	if function == Function.TELEPORT:
		node.teleport_started.disconnect(_on_teleport_started)
		node.teleport_cancelled.disconnect(_on_teleport_ended)
		node.teleport_done.disconnect(_on_teleport_ended)
		_teleporting = false
	elif function == Function.POINTER:
		node.show_laser = _wanted_laser
		_pointer_busy = false
		_pointer_waits = false


# Gives a game function back its wanted state and stops managing it (it may be freed already).
func _release_custom(node: Variant) -> void:
	if is_instance_valid(node):
		node.enabled = _wanted.get(node, node.enabled)
		_wanted.erase(node)
		_written.erase(node)
	else:
		for key: Variant in _wanted.keys():
			if not is_instance_valid(key):
				_wanted.erase(key)
				_written.erase(key)
	if node == _custom_focus:
		_custom_focus = null


# Every function back to what the game wants (the node keeps managing them).
func _restore() -> void:
	for node: Variant in _wanted.keys():
		if is_instance_valid(node):
			node.enabled = _wanted[node]
			_written[node] = _wanted[node]
	_set_laser(false, true)
	_pointer_busy = false
	_pointer_waits = false
	if _focus != Function.NONE:
		_focus = Function.NONE
		focus_changed.emit(_focus)


func _forget() -> void:
	for function: Function in _nodes.keys():
		_release(function)
	for node: Variant in _customs:
		_release_custom(node)
	_customs.clear()
	_nodes.clear()
	_wanted.clear()
	_written.clear()
	_dirty = true


func _on_hand_children_changed(_node: Node) -> void:
	_dirty = true


func _on_teleport_started() -> void:
	_teleporting = true


func _on_teleport_ended() -> void:
	_teleporting = false
