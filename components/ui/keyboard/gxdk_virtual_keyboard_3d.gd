#-------------------------------------------------------------------------------
# gxdk_virtual_keyboard_3d.gd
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
class_name GXDKVirtualKeyboard3D
extends Node3D

## A [GXDKVirtualKeyboard] ready to use in 3D: it builds its [SubViewport] and its
## [GXDKUI2Din3D] panel, so it works with the [GXDKPointer] and the fingertip
## ([GXDKFingertipTouch]).
##
## It opens by itself when a [LineEdit] or [TextEdit] gains the focus ([member open_on_focus]) and
## closes on Enter or Cancel ([member close_on_submit], [member close_on_cancel]). Closed, it is
## hidden and its panel is out of the physics, so no ray hits it.[br]
## It stays where it is placed, or with [member follow_player] it floats in front of the player
## ([member follow_target], by default the current camera) and turns to face it. With
## [member place_on_open] a fixed keyboard is placed in front of the player once when it opens.

## Emitted when it opens.
signal opened

## Emitted when it closes.
signal closed

## Which layout to show (the full keyboard or the number pad).
@export var mode: GXDKVirtualKeyboard.Mode = GXDKVirtualKeyboard.Mode.FULL:
	set(value):
		mode = value
		_update_size()

## Size of the panel's viewport for each layout, in pixels.
@export var full_viewport_size: Vector2i = Vector2i(1000, 400):
	set(value):
		full_viewport_size = value
		_update_size()

@export var number_viewport_size: Vector2i = Vector2i(330, 400):
	set(value):
		number_viewport_size = value
		_update_size()

## Size of a pixel of the viewport in the world, in metres (0.0006: the full keyboard is 60 cm
## wide).
@export_range(0.0001, 0.005, 0.0001) var metres_per_pixel: float = 0.0006:
	set(value):
		metres_per_pixel = value
		_update_size()

## Open when the game starts.
@export var open_on_start: bool = true

## Open when a [LineEdit] or [TextEdit] gains the focus.
@export var open_on_focus: bool = true

## Close when Enter submits.
@export var close_on_submit: bool = true

## Close when Cancel is pressed.
@export var close_on_cancel: bool = true

@export_group("Placement")

## Float in front of the player and face it.
@export var follow_player: bool = false

## What to follow and face. Empty: the current camera (the player's head).
@export var follow_target: Node3D

## Horizontal distance in front of [member follow_target], in metres.
@export_range(0.1, 3.0, 0.01) var follow_distance: float = 0.45

## How far below [member follow_target], in metres.
@export_range(-1.0, 2.0, 0.01) var follow_drop: float = 0.3

## How fast it catches up when following (0: at once).
@export_range(0.0, 30.0, 0.1) var follow_speed: float = 6.0

## Place it in front of the player once each time it opens (for a keyboard that does not
## follow).
@export var place_on_open: bool = false

var _viewport: SubViewport
var _keyboard: GXDKVirtualKeyboard
var _ui: GXDKUI2Din3D
var _open: bool = false


## The keyboard inside the panel (for its signals and options).
func get_keyboard() -> GXDKVirtualKeyboard:
	return _keyboard


## The panel that shows it.
func get_panel() -> GXDKUI2Din3D:
	return _ui


## Opens the keyboard, typing into [param field] if given.
func open(field: Control = null) -> void:
	if field and _keyboard:
		_keyboard.set_target(field)
	if _open:
		return
	_open = true
	visible = true
	if _ui:
		_ui.process_mode = Node.PROCESS_MODE_INHERIT
	if not Engine.is_editor_hint() and (follow_player or place_on_open):
		_place(1.0)
	opened.emit()


## Closes the keyboard (hidden, and no ray hits it).
func close() -> void:
	if not _open:
		return
	_open = false
	visible = false
	if _ui:
		_ui.process_mode = Node.PROCESS_MODE_DISABLED
	closed.emit()


## True while it is open.
func is_open() -> bool:
	return _open


func _ready() -> void:
	# Rendered only when a key changes (KIT-52), at most once a frame as before.
	var viewport := GXDKFrameLimitedSubViewport.new()
	viewport.update_on_change = true
	viewport.target_fps = -1
	_viewport = viewport
	_viewport.name = "Viewport"
	_viewport.disable_3d = true
	add_child(_viewport, false, Node.INTERNAL_MODE_BACK)
	_keyboard = GXDKVirtualKeyboard.new()
	_keyboard.name = "Keyboard"
	_viewport.add_child(_keyboard)
	_keyboard.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui = GXDKUI2Din3D.new()
	_ui.name = "Panel"
	_ui.display_viewport = _viewport
	add_child(_ui, false, Node.INTERNAL_MODE_BACK)
	_update_size()
	if Engine.is_editor_hint():
		return
	_keyboard.target_changed.connect(_on_target_changed)
	_keyboard.text_submitted.connect(_on_text_submitted)
	_keyboard.cancelled.connect(_on_cancelled)
	_open = true
	if not open_on_start:
		close()
	elif follow_player or place_on_open:
		_place.call_deferred(1.0)


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or not _open or not follow_player:
		return
	_place(1.0 if follow_speed <= 0.0 else clampf(follow_speed * delta, 0.0, 1.0))


func _update_size() -> void:
	if not _viewport:
		return
	var pixels := full_viewport_size if mode == GXDKVirtualKeyboard.Mode.FULL \
		else number_viewport_size
	_viewport.size = pixels
	_keyboard.mode = mode
	_keyboard.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.display_size = Vector2(pixels) * metres_per_pixel


# Moves towards the place in front of the followed node by [param weight] (1: all the way).
func _place(weight: float) -> void:
	var head := follow_target
	if not is_instance_valid(head):
		head = get_viewport().get_camera_3d() if get_viewport() else null
	if not head or not head.is_inside_tree():
		return
	# The player's up: the XR origin's, which turns with gravity (P27) on a wall or a planet.
	var up := Vector3.UP
	var origin := GXDK.get_xr_origin(head) as Node3D
	if origin:
		up = origin.global_basis.y.normalized()
	var forward := -head.global_basis.z
	forward -= up * forward.dot(up)
	if forward.length_squared() < 0.0001:
		forward = -origin.global_basis.z if origin else Vector3.FORWARD
		forward -= up * forward.dot(up)
	forward = forward.normalized()
	var spot := head.global_position + forward * follow_distance - up * follow_drop
	# The panel shows its +Z side: -Z points away from the head.
	var goal := Transform3D(Basis.looking_at(spot - head.global_position, up), spot)
	global_transform = goal if weight >= 1.0 else global_transform.interpolate_with(goal, weight)


func _on_target_changed(field: Control) -> void:
	if field and open_on_focus:
		open()


func _on_text_submitted(_text: String) -> void:
	if close_on_submit:
		close()


func _on_cancelled() -> void:
	if close_on_cancel:
		close()
