#-------------------------------------------------------------------------------
# gxdk_wrist_panel.gd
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
class_name GXDKWristPanel
extends GXDKHandAttachment

## A panel on the wrist that shows when the palm faces the head.
##
## Put it under a [GXDKCollisionHand] (it is a [GXDKHandAttachment]: [member bone_name] and the
## offsets place it on the wrist or the palm) and add the panel as its children: a
## [GXDKUI2Din3D], [GXDKPressButton]s or any 3D node. It shows them when the palm of that hand
## faces the head (within [member show_angle]) and the head looks at the hand (within
## [member look_angle]) for [member show_delay] seconds, and hides them when that stops for
## [member hide_delay] seconds, growing and shrinking over [member fade_time]. While hidden its
## children do not process and their bodies leave the physics world, so the other hand's pointer
## or fingertip cannot press them.[br][br]
## It works with controllers and with hand tracking (it reads the hand's pose); the palm is the
## hand's +X on the left hand and -X on the right one, or [member palm_normal].

## Emitted when the panel starts showing.
signal panel_shown
## Emitted when the panel has hidden.
signal panel_hidden

#region Export variables
## Off, the panel stays hidden.
@export var enabled: bool = true:
	set(value):
		enabled = value
		if not enabled and is_inside_tree() and not Engine.is_editor_hint():
			_set_wanted(false)

## Shows the panel whatever the hand does (a tutorial, a test, the editor preview).
@export var always_show: bool = false

## Palm direction in the hand's space; zero takes it from the hand's side (+X left, -X right).
@export var palm_normal: Vector3 = Vector3.ZERO

@export_group("Show and hide")

## Largest angle between the palm and the direction to the head to show the panel.
@export_range(0.0, 90.0, 1.0, "radians_as_degrees") var show_angle: float = deg_to_rad(40.0)

## Angle above which a shown panel hides (larger than [member show_angle], so it does not flicker).
@export_range(0.0, 120.0, 1.0, "radians_as_degrees") var hide_angle: float = deg_to_rad(60.0)

## Largest angle between where the head looks and the hand; 0 does not check it.
@export_range(0.0, 180.0, 1.0, "radians_as_degrees") var look_angle: float = deg_to_rad(60.0)

## Farthest the hand can be from the head.
@export_range(0.1, 2.0, 0.01, "suffix:m") var max_distance: float = 0.8

## Seconds the palm must face the head before showing.
@export_range(0.0, 2.0, 0.01, "suffix:s") var show_delay: float = 0.25

## Seconds the palm must look away before hiding.
@export_range(0.0, 2.0, 0.01, "suffix:s") var hide_delay: float = 0.15

## Seconds to grow from nothing to full size, and back.
@export_range(0.0, 1.0, 0.01, "suffix:s") var fade_time: float = 0.15

## Hidden while this hand holds something (its [GXDKPickup]).
@export var hide_while_holding: bool = true
#endregion

#region Private variables
var _wanted: bool = false
var _timer: float = 0.0
var _amount: float = 0.0
var _is_shown: bool = false
var _content_shown: bool = true
var _pickup: GXDKPickup
#endregion


#region Public functions
## Returns true while the panel is shown (also while it grows or shrinks).
func is_shown() -> bool:
	return _is_shown


## How much the panel is shown, from 0 (hidden) to 1.
func get_amount() -> float:
	return _amount


## Returns true if the palm faces the head now (without the delays).
func is_palm_facing_head() -> bool:
	return _palm_facing(show_angle)
#endregion


#region Private functions
func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_amount = 0.0
	_set_content_shown(false)
	_apply_amount()


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return

	var facing: bool
	if not enabled:
		facing = false
	elif always_show:
		facing = true
	else:
		facing = _palm_facing(hide_angle if _wanted else show_angle) and not _holding()

	if facing != _wanted:
		_timer += delta
		if _timer >= (show_delay if facing else hide_delay):
			_set_wanted(facing)
	else:
		_timer = 0.0

	var target := 1.0 if _wanted else 0.0
	if _amount != target:
		var step := delta / fade_time if fade_time > 0.0 else 1.0
		_amount = move_toward(_amount, target, step)
		_apply_amount()
		if _amount == 0.0 and _is_shown:
			_is_shown = false
			_set_content_shown(false)
			panel_hidden.emit()


func _set_wanted(value: bool) -> void:
	_wanted = value
	_timer = 0.0
	if _wanted and not _is_shown:
		_is_shown = true
		_set_content_shown(true)
		panel_shown.emit()


func _apply_amount() -> void:
	# Grow from the anchor with an ease, never to an exact zero (a singular basis).
	var s := maxf(ease(_amount, -2.0), 0.001)
	for child in get_children():
		if child is Node3D:
			child.scale = Vector3.ONE * s


func _set_content_shown(value: bool) -> void:
	if _content_shown == value:
		return
	_content_shown = value
	for child in get_children():
		child.process_mode = Node.PROCESS_MODE_INHERIT if value else Node.PROCESS_MODE_DISABLED
		if child is Node3D:
			child.visible = value


func _palm_facing(max_angle: float) -> bool:
	var hand := get_xr_collision_hand()
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if not hand or not camera or not hand.get_has_tracking_data():
		return false

	var normal := palm_normal
	if normal == Vector3.ZERO:
		normal = Vector3.RIGHT if hand.hand == 0 else Vector3.LEFT
	var palm := (hand.global_basis * normal).normalized()
	var to_head := camera.global_position - hand.global_position
	if to_head.length() > max_distance or to_head.length() < 0.001:
		return false
	if palm.angle_to(to_head) > max_angle:
		return false
	if look_angle > 0.0 and (-camera.global_basis.z).angle_to(-to_head) > look_angle:
		return false
	return true


func _holding() -> bool:
	if not hide_while_holding:
		return false
	if not is_instance_valid(_pickup) or not _pickup.is_inside_tree():
		_pickup = null
		var hand := get_xr_collision_hand()
		if hand:
			var found := hand.find_children("*", "GXDKPickup", true, false)
			if not found.is_empty():
				_pickup = found[0]
	return _pickup != null and _pickup.has_picked_up()
#endregion
