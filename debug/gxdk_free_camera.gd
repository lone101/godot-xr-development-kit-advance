#-------------------------------------------------------------------------------
# gxdk_free_camera.gd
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

class_name GXDKFreeCamera
extends Camera3D

## Free flying camera to look at the scene without a headset.
##
## [GXDKDesktopSimulator] uses it ([kbd]F2[/kbd] key) and so does the test bench for screenshots,
## but it works alone: add it to the scene, make it current and drive it with keyboard and mouse
## or from code with [method place] and [method look_from]. It comes from [code]CamaraLibre[/code]
## of the game [i]the game[/i].[br]
## Controls: [kbd]W A S D[/kbd] move, [kbd]Q E[/kbd] down and up, [kbd]Shift[/kbd] ×4,
## [kbd]Alt[/kbd] ×0.25, right button held to look (the cursor is only captured while it is
## pressed) and wheel for the speed. It only responds if it is the current camera.

## Emitted when it moves or turns.
signal moved(position: Vector3, rotation_degrees: Vector3)

## Base speed in m/s. The mouse wheel raises and lowers it.
@export_range(0.1, 200.0, 0.1, "suffix:m/s") var speed: float = 6.0

## Degrees of turn per mouse pixel.
@export_range(0.01, 2.0, 0.01) var mouse_sensitivity: float = 0.25

## If [code]false[/code], the camera does not read the keyboard or the mouse (it only moves from
## code).
@export var input_enabled: bool = true

var _looking: bool = false
var _mouse_before := Vector2.ZERO


func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled or not current:
		return
	var button := event as InputEventMouseButton
	if button:
		if button.button_index == MOUSE_BUTTON_RIGHT:
			_set_looking(button.pressed)
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_UP:
			speed = minf(speed * 1.25, 200.0)
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			speed = maxf(speed * 0.8, 0.1)
		return
	var motion := event as InputEventMouseMotion
	if motion and _looking:
		rotation_degrees.y -= motion.relative.x * mouse_sensitivity
		rotation_degrees.x = clampf(rotation_degrees.x - motion.relative.y * mouse_sensitivity,
			-89.0, 89.0)
		rotation_degrees.z = 0.0
		moved.emit(global_position, rotation_degrees)


func _process(delta: float) -> void:
	if not input_enabled or not current:
		if _looking:
			_set_looking(false)
		return
	var dir := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W):
		dir -= basis.z
	if Input.is_physical_key_pressed(KEY_S):
		dir += basis.z
	if Input.is_physical_key_pressed(KEY_A):
		dir -= basis.x
	if Input.is_physical_key_pressed(KEY_D):
		dir += basis.x
	if Input.is_physical_key_pressed(KEY_E):
		dir += Vector3.UP
	if Input.is_physical_key_pressed(KEY_Q):
		dir -= Vector3.UP
	if dir == Vector3.ZERO:
		return
	var v := speed
	if Input.is_physical_key_pressed(KEY_SHIFT):
		v *= 4.0
	if Input.is_physical_key_pressed(KEY_ALT):
		v *= 0.25
	global_position += dir.normalized() * v * delta
	moved.emit(global_position, rotation_degrees)


## Places the camera at [param at] and, if given, with the rotation [param rotation_deg] (degrees).
func place(at: Vector3, rotation_deg := Vector3.INF) -> void:
	global_position = at
	if rotation_deg != Vector3.INF:
		rotation_degrees = rotation_deg
	moved.emit(global_position, rotation_degrees)


## Places the camera at [param from] looking at [param to] (also vertically) and makes it current.
func look_from(from: Vector3, to: Vector3) -> void:
	current = true
	var dir := to - from
	if dir.length() < 0.001:
		place(from)
		return
	var up := Vector3.UP if absf(dir.normalized().y) < 0.99 else Vector3.FORWARD
	look_at_from_position(from, to, up)
	moved.emit(global_position, rotation_degrees)


## Where it is: [code]"x,y,z | pitch,yaw,roll"[/code] (metres and degrees).
func where() -> String:
	return "%.2f,%.2f,%.2f | %.1f,%.1f,%.1f" % [
		global_position.x, global_position.y, global_position.z,
		rotation_degrees.x, rotation_degrees.y, rotation_degrees.z]


func _set_looking(value: bool) -> void:
	if value == _looking:
		return
	_looking = value
	if value:
		_mouse_before = get_viewport().get_mouse_position()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		Input.warp_mouse(_mouse_before)
