#-------------------------------------------------------------------------------
# gxdk_press_button.gd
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
class_name GXDKPressButton
extends Node3D

## A physical 3D button pressed with the fingertip.
##
## The button's top is at this node's origin and it is pressed along its −Y: a
## [GXDKFingertipTouch] (or any [Node3D] in the [code]gxdk_fingertip[/code] group) that comes from
## above inside [member size] pushes [member cap] down, up to [member travel]. It counts as pressed
## past [member press_ratio] of the travel and as released below [member release_ratio]; when
## nothing pushes it, the cap springs back at [member return_speed]. With [member toggle_mode],
## each press switches [member button_pressed].[br][br]
## With [member stop_collision], a small static pad ([member stop_size]) at the bottom of the
## travel stops the physical hand, so the finger can't go through the button. A tip that arrives
## from the side or from below does not press it: it must have been above the top, inside the
## footprint, first.[br][br]
## [method get_button_under] and [method get_button_pushed_by] tell which button a tip is over or
## pushes ([GXDKHandFocus] uses them to give the hand to the fingertip).

## Emitted when the button goes down past [member press_ratio], with the tip that pressed it.
signal pressed(by: Node3D)
## Emitted when the button comes back up past [member release_ratio].
signal released(by: Node3D)
## Emitted in [member toggle_mode] when [member button_pressed] changes.
signal toggled(on: bool)

## How far below the bottom of the travel a tip still counts (m).
const BELOW := 0.03

# Group of extra nodes that count as fingertips.
const _TIP_GROUP := &"gxdk_fingertip"

# Every GXDKPressButton in the tree.
static var _instances: Array[GXDKPressButton] = []

@export var enabled: bool = true
## Node moved down with the press (usually the cap's mesh); it can be empty.
@export var cap: Node3D
## Footprint of the button on its local X and Z (m), centred on the origin.
@export var size: Vector2 = Vector2(0.04, 0.04):
	set(new_value):
		size = new_value
		_update_stop()
## How far the cap goes down (m).
@export_range(0.001, 0.05, 0.001, "suffix:m") var travel: float = 0.01:
	set(new_value):
		travel = new_value
		_update_stop()
## Fraction of [member travel] from which it counts as pressed.
@export_range(0.05, 1.0, 0.01) var press_ratio: float = 0.6
## Fraction of [member travel] below which it counts as released.
@export_range(0.0, 0.95, 0.01) var release_ratio: float = 0.3
## Speed at which the cap comes back up when nothing pushes it (m/s).
@export_range(0.01, 2.0, 0.01, "suffix:m/s") var return_speed: float = 0.2
## Each press switches [member button_pressed] instead of following the finger.
@export var toggle_mode: bool = false
## State of the button: down while pressed, or the toggle state in [member toggle_mode].
@export var button_pressed: bool = false
## A thin static box at the bottom of the travel that stops the physical hand.
@export var stop_collision: bool = true:
	set(new_value):
		stop_collision = new_value
		_update_stop()
## Footprint of the stop box (m): smaller than [member size], centred, so that the fingers next
## to the one that presses (or the thumb) pass beside it.
@export var stop_size: Vector2 = Vector2(0.015, 0.015):
	set(new_value):
		stop_size = new_value
		_update_stop()
## Gap between the bottom of the travel and the stop box (m): about the radius of the hand's
## fingertip collision, so the tip itself can reach the bottom.
@export_range(0.0, 0.03, 0.001, "suffix:m") var stop_margin: float = 0.01:
	set(new_value):
		stop_margin = new_value
		_update_stop()
## Layers of the stop box.
@export_flags_3d_physics var stop_layer: int = GXDKPhysicsLayers.WORLD:
	set(new_value):
		stop_layer = new_value
		_update_stop()

var _offset := 0.0
var _down := false
var _cap_rest: Transform3D
var _has_cap_rest := false
# Tips that came from above, inside the footprint, and the tick they were last seen in.
var _armed: Dictionary = {}
# Ticks of this button, to tell the armed tips that were not seen in this one.
var _tick: int = 0
# Deepest push found in this tick and its tip (_check_tip()).
var _depth: float = 0.0
var _by: Node3D
# The tip that pushes the cap down now.
var _pusher: Node3D
var _stop: StaticBody3D
var _stop_shape: BoxShape3D


## The enabled button [param tip] is over (it came from above inside the footprint and is at most
## [param hover] above the top) or pushes, or null. A tip is only seen while it is enabled.
static func get_button_under(tip: Node3D, hover: float = 0.03) -> GXDKPressButton:
	for button in _instances:
		if button.is_armed_by(tip, hover):
			return button
	return null


## The enabled button whose cap [param tip] pushes down now, or null.
static func get_button_pushed_by(tip: Node3D) -> GXDKPressButton:
	if not tip:
		return null
	for button in _instances:
		if button.enabled and button._pusher == tip:
			return button
	return null


## True while [param tip] is over this button: it came from above inside the footprint, it is at
## most [param hover] above the top, or it pushes the cap.
func is_armed_by(tip: Node3D, hover: float = 0.03) -> bool:
	if not enabled or not is_instance_valid(tip) or not _armed.has(tip):
		return false
	return (global_transform.affine_inverse() * tip.global_position).y <= hover


## The tip that pushes the cap down now, or null.
func get_pusher() -> Node3D:
	return _pusher if is_instance_valid(_pusher) else null


## How far the cap is pushed now (0 to [member travel]).
func get_offset() -> float:
	return _offset


## Presses (and releases) the button from code, as if a finger did it.
func press(by: Node3D = null) -> void:
	_set_down(true, by)
	_set_down(false, by)


func _enter_tree() -> void:
	if not Engine.is_editor_hint() and not _instances.has(self):
		_instances.push_back(self)


func _exit_tree() -> void:
	_instances.erase(self)


func _ready() -> void:
	_update_stop()
	set_physics_process(not Engine.is_editor_hint())


func _physics_process(delta: float) -> void:
	if not enabled:
		_armed.clear()
		_pusher = null
		_move_cap(maxf(_offset - return_speed * delta, 0.0))
		_set_down(false, null)
		return
	# No Array or Dictionary per tick: the tips are visited where they are listed, and an armed tip
	# carries the tick it was last seen in.
	_tick += 1
	_depth = 0.0
	_by = null
	var inv := global_transform.affine_inverse()
	for tip in GXDKFingertipTouch.get_fingertips():
		if is_instance_valid(tip) and tip.enabled:
			_check_tip(tip, inv)
	var tree := get_tree()
	if tree.get_node_count_in_group(_TIP_GROUP) > 0:
		for n in tree.get_nodes_in_group(_TIP_GROUP):
			if n is Node3D and not _is_listed_tip(n):
				_check_tip(n, inv)
	if not _armed.is_empty():
		for tip: Variant in _armed.keys():
			if _armed[tip] != _tick:
				_armed.erase(tip)
	var depth := _depth
	var by := _by
	_by = null
	_pusher = by
	var target := minf(depth, travel)
	if target < _offset:
		target = maxf(target, _offset - return_speed * delta)
	_move_cap(target)
	if not _down and _offset >= travel * press_ratio - 0.00001:
		_set_down(true, by)
	elif _down and _offset <= travel * release_ratio:
		_set_down(false, by)


# One tip of this tick: it arms the button from above inside the footprint, it is forgotten from
# the side or below, and an armed one below the top is a push (the deepest one wins).
func _check_tip(tip: Node3D, inv: Transform3D) -> void:
	if _armed.has(tip):
		_armed[tip] = _tick
	var p: Vector3 = inv * tip.global_position
	var inside := absf(p.x) <= size.x * 0.5 and absf(p.z) <= size.y * 0.5
	# Above the top inside the footprint it arms; from the side or from below it never presses.
	if not inside or p.y < -travel - BELOW:
		_armed.erase(tip)
		return
	if p.y >= 0.0:
		_armed[tip] = _tick
	elif _armed.has(tip) and -p.y > _depth:
		_depth = -p.y
		_by = tip


# True if [param n] (a node of the group) was already visited as an enabled GXDKFingertipTouch.
func _is_listed_tip(n: Node) -> bool:
	return n is GXDKFingertipTouch and (n as GXDKFingertipTouch).enabled \
		and GXDKFingertipTouch.get_fingertips().has(n)


func _set_down(down: bool, by: Node3D) -> void:
	if down == _down:
		return
	_down = down
	if down:
		if toggle_mode:
			button_pressed = not button_pressed
			toggled.emit(button_pressed)
		else:
			button_pressed = true
		pressed.emit(by)
	else:
		if not toggle_mode:
			button_pressed = false
		released.emit(by)


func _move_cap(offset: float) -> void:
	_offset = offset
	if not cap:
		return
	if not _has_cap_rest:
		_cap_rest = cap.transform
		_has_cap_rest = true
	# Written only when it changes: a cap at rest costs no transform update.
	if offset == 0.0:
		if cap.transform != _cap_rest:
			cap.transform = _cap_rest
		return
	var down := cap.get_parent() as Node3D
	var axis := Vector3.DOWN
	if down and down != self:
		axis = (down.global_transform.affine_inverse().basis * global_transform.basis) * Vector3.DOWN
	var moved := Transform3D(_cap_rest.basis, _cap_rest.origin + axis.normalized() * offset)
	if cap.transform != moved:
		cap.transform = moved


func _update_stop() -> void:
	if not is_inside_tree() or Engine.is_editor_hint():
		return
	if not stop_collision:
		if _stop:
			_stop.queue_free()
			_stop = null
		return
	if not _stop:
		_stop = StaticBody3D.new()
		var cs := CollisionShape3D.new()
		_stop_shape = BoxShape3D.new()
		cs.shape = _stop_shape
		_stop.add_child(cs)
		add_child(_stop, false, Node.INTERNAL_MODE_BACK)
	_stop.collision_layer = stop_layer
	_stop.collision_mask = 0
	_stop_shape.size = Vector3(minf(stop_size.x, size.x), 0.01, minf(stop_size.y, size.y))
	_stop.position = Vector3(0.0, -travel - stop_margin - 0.005, 0.0)
