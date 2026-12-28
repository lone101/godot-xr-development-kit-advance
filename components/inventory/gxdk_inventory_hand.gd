#-------------------------------------------------------------------------------
# gxdk_inventory_hand.gd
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
class_name GXDKInventoryHand
extends Node3D

## The inventory gesture of one hand: take items out of the body's slots, store them and choose
## them in the view.
##
## A child of a [GXDKCollisionHand] (next to its [GXDKPickup]); one per hand. It is a game function
## of [GXDKHandFocus] ([constant GXDKHandFocus.CUSTOM_GROUP]):[br]
## - [b]ready[/b] while the hand is in a [GXDKBodySlot] with items (and the pickup has nothing of
## the world within reach: the world wins), or near a tile of the open view;[br]
## - [b]busy[/b] from the grip in a slot until the item is in the hand or the view closes: the
## pickup, the teleport and the pointer of that hand are off meanwhile.[br][br]
## The gesture: the hand in a slot, grip, pull [member GXDKBodySlot.pull_distance] beyond its
## edge: a slot with one tile gives its item to the hand; with more, the [GXDKInventoryView]
## opens. The other hand takes a tile by gripping it (or the fingertip or the laser presses it,
## and the item goes to this hand). Letting go of the grip without choosing closes the view.
## Letting go of a [GXDKInventoryItem] with the hand in a slot stores it.

## Emitted when the gesture changes state ([enum State]).
signal state_changed(state: State)

## State of the gesture.
enum State {
	IDLE, ## Nothing to do with the inventory.
	HOVER, ## In a slot with items: the grip starts a pull.
	PULL, ## Gripping in a slot, not yet pulled out.
	VIEW, ## This hand opened the view and keeps the grip.
	CHOOSE, ## Near a tile of the view opened by the other hand.
	RECEIVE, ## An item is on its way to this hand's pickup (it waits for the pickup to be on).
}

## Grip thresholds, as [GXDKPickup].
const PRESS_ON := 0.8
const PRESS_OFF := 0.6

# Every inventory hand in the tree.
static var _all: Array[GXDKInventoryHand] = []

## Action of the grip ([GXDKPickup.grab_action] of the sibling pickup when empty).
@export var grab_action: String = ""

## Distance (m) from the hand's grab point to a tile's centre to take it with the grip.
@export_range(0.01, 0.2, 0.005, "suffix:m") var tile_reach: float = 0.05

## If disabled ([GXDKHandFocus] switches it), the hand does not start a gesture. A gesture under
## way goes on until it ends.
var enabled: bool = true:
	set(value):
		enabled = value
		if not enabled and (_state == State.HOVER or _state == State.CHOOSE):
			_set_state(State.IDLE)

var _hand: GXDKCollisionHand
var _pickup: GXDKPickup
var _body: GXDKBodyInventory
var _state: State = State.IDLE
var _slot: GXDKBodySlot
var _pressed: bool = false
var _tile: Dictionary = {}
var _pending: PhysicsBody3D
var _pending_slot: GXDKBodySlot


## The [GXDKInventoryHand] of [param hand], or null.
static func get_for(hand: Node) -> GXDKInventoryHand:
	for h in _all:
		if is_instance_valid(h) and h._hand == hand:
			return h
	return null


## Every inventory hand in the tree.
static func get_all() -> Array[GXDKInventoryHand]:
	var out: Array[GXDKInventoryHand] = []
	for h in _all:
		if is_instance_valid(h):
			out.push_back(h)
	return out


## Puts [param body] in the hand of [param pickup] (it lets go of what it held). The body should be
## a grabbable [RigidBody3D]; its first [GXDKGrabPoint] for that hand is used.
static func hand_to_pickup(pickup: GXDKPickup, body: PhysicsBody3D) -> void:
	if not pickup or not is_instance_valid(body):
		return
	if pickup.has_picked_up():
		pickup.drop_held_object()
	var grab := GXDKPickup.GrabObject.new()
	grab.body = body
	var left := false
	var hand := pickup.get_xr_collision_hand()
	if hand:
		left = hand.hand == 0
	for child in body.get_children():
		var point := child as GXDKGrabPoint
		if point and point.enabled and (point.left_hand if left else point.right_hand):
			grab.grab_point = point
			break
	grab.collision_point = body.global_position
	grab.collision_normal = -pickup.global_basis.x if left else pickup.global_basis.x
	pickup.pickup_object(grab)


## The state of the gesture.
func get_state() -> State:
	return _state


## The hand this node serves.
func get_hand() -> GXDKCollisionHand:
	return _hand


## The slot the hand is in or pulling from (null if none).
func get_slot() -> GXDKBodySlot:
	return _slot


## True while the grip is pressed.
func is_gripping() -> bool:
	return _pressed


## Puts the item of tile [param index] of [param section] in this hand (the view chose it).
func receive(section: StringName, index: int, slot: GXDKBodySlot) -> void:
	if not _body:
		return
	var body := _body.take(section, index, _hand, slot, false)
	if body:
		_pending = body
		_pending_slot = slot
		_set_state(State.RECEIVE)
		_give_pending()


#region Hand focus
func _xr_focus_busy() -> bool:
	# Not while receiving: the hand focus has to turn the pickup back on to take the item.
	return _state == State.PULL or _state == State.VIEW


func _xr_focus_ready() -> bool:
	return _state == State.HOVER or _state == State.CHOOSE
#endregion


func _enter_tree() -> void:
	if Engine.is_editor_hint():
		return
	if not _all.has(self):
		_all.push_back(self)
	_hand = GXDKCollisionHand.get_xr_collision_hand(self)


func _exit_tree() -> void:
	_all.erase(self)
	if _pickup and _pickup.dropped.is_connected(_on_dropped):
		_pickup.dropped.disconnect(_on_dropped)


func _ready() -> void:
	add_to_group(GXDKHandFocus.CUSTOM_GROUP)
	if Engine.is_editor_hint():
		set_physics_process(false)
		return
	if _hand:
		_pickup = GXDKPickup.get_pickup(_hand)
	if _pickup:
		_pickup.dropped.connect(_on_dropped)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	var p := get_parent()
	while p and not p is GXDKCollisionHand:
		p = p.get_parent()
	if not p:
		warnings.append("GXDKInventoryHand must be below a GXDKCollisionHand.")
	elif not GXDKPickup.get_pickup(p as Node3D):
		warnings.append("The hand needs a GXDKPickup to receive the items.")
	return warnings


func _physics_process(_delta: float) -> void:
	if not _hand:
		return
	if not _body or not is_instance_valid(_body):
		_body = GXDKBodyInventory.get_for(_hand)
		if not _body:
			return
	var was := _pressed
	var value := _grip_value()
	_pressed = value > (PRESS_OFF if _pressed else PRESS_ON)
	var just_pressed := _pressed and not was
	var released := was and not _pressed
	match _state:
		State.RECEIVE:
			if released or not _pressed:
				_return_pending()
			else:
				_give_pending()
		State.PULL:
			if released:
				_set_state(State.IDLE)
			elif _slot.is_pulled_out(_hand.global_position):
				_pull_out()
		State.VIEW:
			var view := _body.view
			if released or not view or not view.is_open() or _body.get_view_hand() != _hand:
				if view and view.is_open() and _body.get_view_hand() == _hand:
					_body.close_view()
				_set_state(State.IDLE)
		_:
			_idle(just_pressed)
	# GXDK Advance (P62): a grip that took something from the inventory is not for a late grab.
	if _pickup and _state in [State.PULL, State.VIEW, State.RECEIVE]:
		_pickup.cancel_late_grab()


func _idle(just_pressed: bool) -> void:
	var busy := _pickup and (_pickup.has_picked_up() or _pickup.get_closest_body() != null)
	if not enabled or busy:
		_slot = null
		_tile = {}
		_set_state(State.IDLE)
		return
	# Near a tile of a view opened by the other hand.
	var view := _body.view
	if view and view.is_open() and _body.get_view_hand() != _hand:
		_tile = view.get_tile_near(get_grab_point(), tile_reach)
		if not _tile.is_empty():
			if just_pressed:
				var other := GXDKInventoryHand.get_for(_body.get_view_hand())
				receive(_tile.section, _tile.index, _body.get_view_slot())
				_body.close_view(false)
				if other:
					other._set_state(State.IDLE)
				return
			_set_state(State.CHOOSE)
			return
	_tile = {}
	var slot := _body.get_slot_of(_hand)
	if slot and not slot.get_entries().is_empty():
		_slot = slot
		if just_pressed:
			_set_state(State.PULL)
		else:
			_set_state(State.HOVER)
		return
	_slot = null
	_set_state(State.IDLE)


# Pulled out of the slot: the single item to the hand, or the view.
func _pull_out() -> void:
	var entries := _slot.get_entries()
	if entries.is_empty():
		_set_state(State.IDLE)
		return
	if entries.size() == 1 or not _body.view:
		receive(entries[0].section, entries[0].index, _slot)
		return
	if _body.open_view(_slot, _hand):
		_set_state(State.VIEW)
	else:
		_set_state(State.IDLE)


func _give_pending() -> void:
	if not is_instance_valid(_pending):
		_pending = null
		_set_state(State.IDLE)
		return
	# Keep it at the hand until the pickup can take it (the hand focus turns it on again).
	_pending.global_transform = _hand.global_transform
	if _pending is RigidBody3D:
		(_pending as RigidBody3D).linear_velocity = Vector3.ZERO
		(_pending as RigidBody3D).angular_velocity = Vector3.ZERO
	if not _pickup or not _pickup.enabled:
		return
	hand_to_pickup(_pickup, _pending)
	_pending = null
	_pending_slot = null
	_set_state(State.IDLE)


# The grip was let go before the pickup took the item: back to the inventory.
func _return_pending() -> void:
	if is_instance_valid(_pending) and _body.get_inventory():
		_body.get_inventory().store(_pending)
	_pending = null
	_pending_slot = null
	_set_state(State.IDLE)


func _on_dropped(_by: GXDKPickup, what: PhysicsBody3D) -> void:
	if not _body or not is_instance_valid(what) or what.is_queued_for_deletion():
		return
	# Still held by the other hand, or let go because the inventory is storing it.
	var inventory := _body.get_inventory()
	if GXDKPickup.picked_up_by(what) or inventory and inventory.is_storing(what):
		return
	_body.try_store(what, _hand)


## Point of the hand that takes a tile (the pickup's detection centre), in the world.
func get_grab_point() -> Vector3:
	if _pickup:
		return _pickup.global_transform * _pickup.detection_offset
	return _hand.global_position


func _grip_value() -> float:
	var action := grab_action
	if action == "" and _pickup:
		action = _pickup.grab_action
	if action == "":
		action = "grip"
	var input: Variant = _hand.get_input(action)
	return float(input) if input != null else 0.0


func _set_state(state: State) -> void:
	if state == _state:
		return
	_state = state
	if state == State.IDLE:
		_slot = null
	state_changed.emit(state)
