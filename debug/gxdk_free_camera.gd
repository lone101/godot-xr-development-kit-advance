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

## Cámara de vuelo libre para mirar la escena sin casco.
##
## La usa [GXDKDesktopSimulator] (tecla [kbd]F2[/kbd]) y el banco de testing para las capturas,
## pero vale sola: se añade a la escena, se hace actual y se pilota con el teclado y el ratón o
## desde código con [method place] y [method look_from]. Viene de [code]CamaraLibre[/code] del
## juego [i]the game[/i].[br]
## Controles: [kbd]W A S D[/kbd] mover, [kbd]Q E[/kbd] bajar y subir, [kbd]Shift[/kbd] ×4,
## [kbd]Alt[/kbd] ×0,25, botón derecho mantenido para mirar (el cursor se captura solo mientras
## está pulsado) y rueda para la velocidad. Solo responde si es la cámara actual.

## Se emite al moverse o girar.
signal moved(position: Vector3, rotation_degrees: Vector3)

## Velocidad base en m/s. La rueda del ratón la sube y la baja.
@export_range(0.1, 200.0, 0.1, "suffix:m/s") var speed: float = 6.0

## Grados de giro por píxel de ratón.
@export_range(0.01, 2.0, 0.01) var mouse_sensitivity: float = 0.25

## Si es [code]false[/code], la cámara no lee el teclado ni el ratón (solo se mueve por código).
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


## Coloca la cámara en [param at] y, si se da, con el giro [param rotation_deg] (grados).
func place(at: Vector3, rotation_deg := Vector3.INF) -> void:
	global_position = at
	if rotation_deg != Vector3.INF:
		rotation_degrees = rotation_deg
	moved.emit(global_position, rotation_degrees)


## Coloca la cámara en [param from] mirando a [param to] (también en vertical) y la hace actual.
func look_from(from: Vector3, to: Vector3) -> void:
	current = true
	var dir := to - from
	if dir.length() < 0.001:
		place(from)
		return
	var up := Vector3.UP if absf(dir.normalized().y) < 0.99 else Vector3.FORWARD
	look_at_from_position(from, to, up)
	moved.emit(global_position, rotation_degrees)


## Dónde está: [code]"x,y,z | pitch,yaw,roll"[/code] (metros y grados).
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
