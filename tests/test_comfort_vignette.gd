#-------------------------------------------------------------------------------
# test_comfort_vignette.gd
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

extends Node3D

## Prueba sin casco de [GXDKComfortVignette] (issue #8 del fork), con un [XROrigin3D] movido a
## mano como lo haría un proveedor de movimiento:[br]
## 1. Quieto: intensidad 0 y el cuadrado oculto.[br]
## 2. El origen avanza a 2,5 m/s: la intensidad llega a [member GXDKComfortVignette.max_intensity]
## y el cuadrado se ve.[br]
## 3. Al parar, vuelve a 0 y se oculta.[br]
## 4. La cabeza se mueve a 2,5 m/s dentro del origen (andar de verdad): no se enciende.[br]
## 5. Un giro de 30° en un frame (giro a pasos): destello de
## [member GXDKComfortVignette.snap_flash] que se apaga solo.[br]
## 6. Giro continuo a 120°/s: llega al máximo.[br]
## 7. Un salto de 5 m en un frame (teletransporte): no se enciende.[br]
## Con carpeta (y ventana), captura de la viñeta al máximo: [code]-- <carpeta>[/code].
## Uso: [code]res://tests/test_comfort_vignette.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")

var _failures: Array[String] = []
var _origin: XROrigin3D
var _camera: XRCamera3D
var _vignette: GXDKComfortVignette


func _ready() -> void:
	Bench.add_environment(self)
	for i in 5:
		Bench.add_box(self, Vector3(-2.0 + i, 0.5, -3.0), Vector3(0.6, 1.0, 0.6),
			Color.from_hsv(i / 5.0, 0.6, 0.9))
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(10, 0.1, 10), Color(0.35, 0.35, 0.38))
	_origin = XROrigin3D.new()
	add_child(_origin)
	_camera = XRCamera3D.new()
	_camera.position = Vector3(0, 1.7, 0)
	_origin.add_child(_camera)
	_vignette = GXDKComfortVignette.new()
	_camera.add_child(_vignette)
	await _frames(10)
	var quad := _vignette.get_child(0, true) as MeshInstance3D

	_check(is_zero_approx(_vignette.intensity) and not quad.visible, "1. quieto: apagada")

	var step := 2.5 / Engine.physics_ticks_per_second
	for i in 60:
		_origin.position.z -= step
		await get_tree().physics_frame
	_check(absf(_vignette.intensity - _vignette.max_intensity) < 0.01 and quad.visible,
		"2. andando a 2,5 m/s: al máximo (%.2f)" % _vignette.intensity)
	if Bench.can_capture() and Bench.arg_str(0, "") != "":
		_vignette.enabled = false
		_vignette.enabled = true
		_vignette.intensity = _vignette.max_intensity
		_vignette.release = 0.01
		_camera.current = true
		await Bench.capture(get_tree(), Bench.arg_str(0, ""), "comfort_vignette")
		_vignette.release = 2.0

	await _frames(90)
	_check(is_zero_approx(_vignette.intensity) and not quad.visible,
		"3. al parar se apaga (%.2f)" % _vignette.intensity)

	var peak := 0.0
	for i in 60:
		_camera.position.z -= step
		await get_tree().physics_frame
		peak = maxf(peak, _vignette.intensity)
	_check(is_zero_approx(peak), "4. andar de verdad no la enciende (%.2f)" % peak)

	_origin.rotate_y(deg_to_rad(30.0))
	await get_tree().physics_frame
	_check(absf(_vignette.intensity - _vignette.snap_flash) < 0.05,
		"5. giro a pasos: destello (%.2f)" % _vignette.intensity)
	await _frames(60)
	_check(is_zero_approx(_vignette.intensity), "5. el destello se apaga")

	var turn := deg_to_rad(120.0) / Engine.physics_ticks_per_second
	for i in 60:
		_origin.rotate_y(turn)
		await get_tree().physics_frame
	_check(absf(_vignette.intensity - _vignette.max_intensity) < 0.01,
		"6. girando a 120°/s: al máximo (%.2f)" % _vignette.intensity)
	await _frames(90)

	_origin.position.x += 5.0
	await get_tree().physics_frame
	peak = _vignette.intensity
	await get_tree().physics_frame
	peak = maxf(peak, _vignette.intensity)
	_check(is_zero_approx(peak), "7. teletransporte: no se enciende (%.2f)" % peak)

	Bench.finish(get_tree(), "comfort_vignette", _failures)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FALLO ") + what)
	if not ok:
		_failures.append(what)
