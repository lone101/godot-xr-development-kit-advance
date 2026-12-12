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

## Headless test of [GXDKComfortVignette] (fork issue #8), with an [XROrigin3D] moved by hand as a
## movement provider would:[br]
## 1. Still: intensity 0 and the quad hidden.[br]
## 2. The origin moves forwards at 2.5 m/s: the intensity reaches
## [member GXDKComfortVignette.max_intensity] and the quad is visible.[br]
## 3. When stopping, it goes back to 0 and hides.[br]
## 4. The head moves at 2.5 m/s inside the origin (real walking): it does not turn on.[br]
## 5. A 30° turn in one frame (snap turn): a flash of
## [member GXDKComfortVignette.snap_flash] that fades by itself.[br]
## 6. Continuous turn at 120°/s: it reaches the maximum.[br]
## 7. A 5 m jump in one frame (teleport): it does not turn on.[br]
## With a folder (and a window), a screenshot of the vignette at its maximum: [code]--
## <folder>[/code].
## Usage: [code]res://tests/test_comfort_vignette.tscn[/code]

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
	await Bench.physics_frames(get_tree(), 10)
	var quad := _vignette.get_child(0, true) as MeshInstance3D

	_check(is_zero_approx(_vignette.intensity) and not quad.visible, "1. quieto: apagada")

	var step := 2.5 / Engine.physics_ticks_per_second
	for i in 60:
		_origin.position.z -= step
		await get_tree().physics_frame
	_check(absf(_vignette.intensity - _vignette.max_intensity) < 0.01 and quad.visible,
		"2. walking at 2.5 m/s: at the maximum (%.2f)" % _vignette.intensity)
	if Bench.can_capture() and Bench.arg_str(0, "") != "":
		_vignette.enabled = false
		_vignette.enabled = true
		_vignette.intensity = _vignette.max_intensity
		_vignette.release = 0.01
		_camera.current = true
		await Bench.capture(get_tree(), Bench.arg_str(0, ""), "comfort_vignette")
		_vignette.release = 2.0

	await Bench.physics_frames(get_tree(), 90)
	_check(is_zero_approx(_vignette.intensity) and not quad.visible,
		"3. it turns off when stopping (%.2f)" % _vignette.intensity)

	var peak := 0.0
	for i in 60:
		_camera.position.z -= step
		await get_tree().physics_frame
		peak = maxf(peak, _vignette.intensity)
	_check(is_zero_approx(peak), "4. real walking does not turn it on (%.2f)" % peak)

	_origin.rotate_y(deg_to_rad(30.0))
	await get_tree().physics_frame
	_check(absf(_vignette.intensity - _vignette.snap_flash) < 0.05,
		"5. giro a pasos: destello (%.2f)" % _vignette.intensity)
	await Bench.physics_frames(get_tree(), 60)
	_check(is_zero_approx(_vignette.intensity), "5. the flash fades")

	var turn := deg_to_rad(120.0) / Engine.physics_ticks_per_second
	for i in 60:
		_origin.rotate_y(turn)
		await get_tree().physics_frame
	_check(absf(_vignette.intensity - _vignette.max_intensity) < 0.01,
		"6. turning at 120°/s: at the maximum (%.2f)" % _vignette.intensity)
	await Bench.physics_frames(get_tree(), 90)

	_origin.position.x += 5.0
	await get_tree().physics_frame
	peak = _vignette.intensity
	await get_tree().physics_frame
	peak = maxf(peak, _vignette.intensity)
	_check(is_zero_approx(peak), "7. teleport: it does not turn on (%.2f)" % peak)

	Bench.finish(get_tree(), "comfort_vignette", _failures)


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_failures.append(what)
