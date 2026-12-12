#-------------------------------------------------------------------------------
# test_ui_custom_material.gd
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

## Headless test of [GXDKUI2Din3D] with [member GXDKUI2Din3D.custom_material] (patch P2 and fork
## issue #3):
## [br]1. With a custom material, changing [member GXDKUI2Din3D.display_subrect] or the size of the
## viewport gives no errors (P2).
## [br]2. With a custom material, [code]_process()[/code] no longer recomputes anything every
## frame, not even with a viewport with a transparent background (#3).
## [br]3. Without a custom material, the new size of the viewport is applied once.
## Usage: [code]res://tests/test_ui_custom_material.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")

## [GXDKUI2Din3D] that counts how many times it recomputes.
class CountingUI extends GXDKUI2Din3D:
	var parameter_calls: int = 0
	var material_calls: int = 0

	func _set_shader_parameters():
		parameter_calls += 1
		super()

	func _update_material():
		material_calls += 1
		super()


var _failures: Array[String] = []


func _ready() -> void:
	await _test_custom_material()
	await _test_default_material()
	Bench.finish(get_tree(), "ui_custom_material", _failures)


func _make_ui(custom: Material) -> CountingUI:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(256, 128)
	viewport.transparent_bg = true
	add_child(viewport)
	var ui := CountingUI.new()
	ui.display_viewport = viewport
	ui.custom_material = custom
	add_child(ui)
	return ui


# 1 and 2. Custom material: no errors and no work every frame.
func _test_custom_material() -> void:
	var material := StandardMaterial3D.new()
	var ui := await _make_ui(material)
	await Bench.process_frames(get_tree(), 3)
	ui.display_subrect = Rect2i(0, 0, 128, 64)
	ui.display_viewport.size = Vector2i(512, 256)
	ui.parameter_calls = 0
	ui.material_calls = 0
	await Bench.process_frames(get_tree(), 30)
	if ui.parameter_calls != 0 or ui.material_calls != 0:
		_failures.append("with a custom material it recomputes every frame (%d parameters, %d material)"
			% [ui.parameter_calls, ui.material_calls])
	var display := ui.find_children("*", "MeshInstance3D", true, false)
	if display.is_empty() or (display[0] as MeshInstance3D).material_override != material:
		_failures.append("with a custom material, the screen does not use that material")
	ui.display_viewport.queue_free()
	ui.queue_free()
	await Bench.process_frames(get_tree(), 2)


# 3. Without a custom material: the size change is applied once, not every frame.
func _test_default_material() -> void:
	var ui := await _make_ui(null)
	await Bench.process_frames(get_tree(), 3)
	ui.parameter_calls = 0
	ui.display_viewport.size = Vector2i(300, 150)
	await Bench.process_frames(get_tree(), 30)
	if ui.parameter_calls != 1:
		_failures.append("without a custom material, the new size is applied %d times (expected 1)"
			% ui.parameter_calls)
	if ui._viewport_size != Vector2i(300, 150):
		_failures.append("without a custom material, the size does not arrive (%s)" % ui._viewport_size)
	ui.display_viewport.queue_free()
	ui.queue_free()
	await Bench.process_frames(get_tree(), 2)
