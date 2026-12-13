#-------------------------------------------------------------------------------
# gxdk_held_action.gd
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
class_name GXDKHeldAction
extends Node

## Takes a controller action (the trigger by default) to the object a hand holds.
##
## While a [GXDKPickup] holds an object, pressing [member action] fires a gun, switches a torch on
## or uses a spray without the game having to find the held object itself. For each press and
## release it emits [signal pressed] and [signal released] and, if the held body has them, calls
## its methods:[br]
## - [code]_xr_held_action(pickup: GXDKPickup, pressed: bool)[/code] on each press and release;[br]
## - [code]_xr_held_action_value(pickup: GXDKPickup, value: float)[/code] every physics frame while
##   held, with the analog value (0 to 1), for objects that need it (a variable spray).[br][br]
## As a child of a [GXDKPickup] it only serves that hand; anywhere else (under the player, or in
## the scene) it serves every [GXDKPickup]. With two hands holding the same object, each one acts
## on its own and the [code]pickup[/code] parameter says which. A hand that grabs with the action
## already pressed does not count until it releases it, and dropping the object while pressed
## sends the release.[br][br]
## It reads the action from the hand's [GXDKCollisionHand] or, without one, from its
## [XRController3D], so it also works with [GXDKDesktopSimulator].

## Emitted when [param pickup] presses [member action] while holding [param what].
signal pressed(pickup: GXDKPickup, what: PhysicsBody3D)
## Emitted when [param pickup] releases [member action], or drops [param what] while pressing it.
signal released(pickup: GXDKPickup, what: PhysicsBody3D)

## Value from which the action counts as pressed.
const PRESS_ON := 0.8
## Value below which it counts as released again.
const PRESS_OFF := 0.6
# The state of a pickup without one (read only, so no Dictionary is made to read it).
const _NO_STATE := {}

# Every GXDKHeldAction in the tree.
static var _instances: Array[GXDKHeldAction] = []

## If disabled, nothing is read or sent (a held action in progress is released).
@export var enabled: bool = true:
	set(new_value):
		enabled = new_value
		if not enabled:
			_release_all()

## Controller action of the OpenXR action map ([code]float[/code] or [code]bool[/code]).
@export var action: String = "trigger"

# Per pickup: { "what": PhysicsBody3D, "pressed": bool, "armed": bool, "value": float }.
var _state: Dictionary = {}


## True if any [GXDKHeldAction] has [param pickup] pressing its action while it holds something.
static func is_pressed_by(pickup: GXDKPickup) -> bool:
	for held in _instances:
		if is_instance_valid(held) and held.is_pressed(pickup):
			return true
	return false


## Analog value (0 to 1) of [member action] on [param pickup] while it holds something; 0 otherwise.
func get_value(pickup: GXDKPickup) -> float:
	var s: Dictionary = _state.get(pickup, _NO_STATE)
	return s.get("value", 0.0)


## True while [param pickup] holds something and presses [member action].
func is_pressed(pickup: GXDKPickup) -> bool:
	var s: Dictionary = _state.get(pickup, _NO_STATE)
	return s.get("pressed", false)


## Pickups this node serves: its parent if it is a [GXDKPickup], otherwise all of them.
func get_pickups() -> Array[GXDKPickup]:
	var parent := get_parent() as GXDKPickup
	if parent:
		return [parent]
	var out: Array[GXDKPickup] = []
	for pickup: GXDKPickup in GXDKPickup._pickup_handlers:
		if is_instance_valid(pickup):
			out.push_back(pickup)
	return out


func _enter_tree() -> void:
	if not Engine.is_editor_hint() and not _instances.has(self):
		_instances.push_back(self)


func _ready() -> void:
	set_physics_process(not Engine.is_editor_hint())


func _exit_tree() -> void:
	_release_all()
	_instances.erase(self)


func _physics_process(_delta: float) -> void:
	if not enabled:
		return
	# The pickups of get_pickups(), without building its Array (nor a Dictionary) every tick.
	var parent := get_parent() as GXDKPickup
	if parent:
		_update(parent)
	else:
		for pickup: GXDKPickup in GXDKPickup._pickup_handlers:
			if is_instance_valid(pickup):
				_update(pickup)
	if _state.is_empty():
		return
	for pickup: Variant in _state.keys():
		if not _serves(pickup, parent):
			_end(pickup)


# True if [param pickup] is one of get_pickups() ([param parent] is the parent pickup, if any).
func _serves(pickup: Variant, parent: GXDKPickup) -> bool:
	if not is_instance_valid(pickup):
		return false
	return pickup == parent if parent else GXDKPickup._pickup_handlers.has(pickup)


func _update(pickup: GXDKPickup) -> void:
	var what := pickup.get_picked_up()
	var s: Dictionary = _state.get(pickup, _NO_STATE)
	if s and s.what != what:
		_end(pickup)
		s = {}
	if not what:
		return
	var value := clampf(_read(pickup), 0.0, 1.0)
	if not s:
		# Grabbing with the action already pressed does not count until it is released.
		s = { "what": what, "pressed": false, "armed": value < PRESS_OFF, "value": value }
		_state[pickup] = s
	s.value = value
	if not s.armed:
		s.armed = value < PRESS_OFF
	elif not s.pressed and value > PRESS_ON:
		s.pressed = true
		_send(pickup, what, true)
	elif s.pressed and value < PRESS_OFF:
		s.pressed = false
		_send(pickup, what, false)
	if is_instance_valid(what) and what.has_method("_xr_held_action_value"):
		what._xr_held_action_value(pickup, value)


# Forgets [param pickup], releasing the action if it was pressed.
func _end(pickup: Variant) -> void:
	var s: Dictionary = _state.get(pickup, _NO_STATE)
	_state.erase(pickup)
	if s and s.pressed:
		_send(pickup, s.what, false)


func _release_all() -> void:
	for pickup: Variant in _state.keys():
		_end(pickup)


func _send(pickup: Variant, what: PhysicsBody3D, is_pressed_now: bool) -> void:
	var valid_pickup := pickup as GXDKPickup if is_instance_valid(pickup) else null
	if not is_instance_valid(what):
		return
	if what.has_method("_xr_held_action"):
		what._xr_held_action(valid_pickup, is_pressed_now)
	if is_pressed_now:
		pressed.emit(valid_pickup, what)
	else:
		released.emit(valid_pickup, what)


func _read(pickup: GXDKPickup) -> float:
	var v: Variant = null
	var hand := pickup.get_xr_collision_hand()
	if hand:
		v = hand.get_input(action)
	else:
		var controller := GXDK.get_xr_controller(pickup)
		if controller:
			v = controller.get_input(action)
	if v is float:
		return v
	if v is bool:
		return 1.0 if v else 0.0
	return 0.0
