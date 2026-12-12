#-------------------------------------------------------------------------------
# test_ui_on_top.gd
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

## Test of [member GXDKUI2Din3D.always_on_top] and [member GXDKPointer.laser_on_top] (patch P40,
## fork issue #79):[br]
## 1. Off by default: the panel's generated shader has no [code]depth_test_disabled[/code] and no
## forced [code]ALPHA[/code], priority 0; the pointer keeps its shaders and priority 0.[br]
## 2. On, for every combination of [code]transparent_bg[/code], [member GXDKUI2Din3D.unshaded] and
## [member GXDKUI2Din3D.linear_filtering]: [code]depth_test_disabled[/code] and an
## [code]ALPHA[/code] write (transparent pass), the filter kept, and the chosen render priority.
## [br]
## 3. [member GXDKUI2Din3D.custom_material] wins: the display uses it untouched.[br]
## 4. The pointer (and [GXDKFingertipTouch], which inherits it): laser and target without depth
## test, drawn after the panel (higher priority); turned off, back to their shaders and priority 0.
## [br]
## 5. With a window (not headless): a wall between the camera and the panel; the centre of the
## screenshot is the wall's colour with the option off and the panel's with it on. This is the
## check that the shaders compile and draw in the renderer the host runs (Mobile with
## [code]--rendering-method mobile[/code]).
## Usage: [code]res://tests/test_ui_on_top.tscn[/code] (arguments:
## [code]-- <screenshots folder>[/code])

const Bench := preload("res://tests/gxdk_test_bench.gd")

const PANEL_COLOR := Color(0.1, 0.9, 0.2)
const WALL_COLOR := Color(0.6, 0.2, 0.2)
const EYES := Vector3(0, 1.6, 0)
const PANEL := Vector3(0, 1.6, -2.0)
const WALL := Vector3(0, 1.6, -1.0)

var _failures: Array[String] = []


func _ready() -> void:
	await _test_panel_defaults()
	await _test_panel_variants()
	await _test_custom_material()
	await _test_pointer()
	if Bench.can_capture():
		await _test_render()
	Bench.finish(get_tree(), "ui_on_top", _failures)


func _make_viewport(transparent: bool) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(128, 64)
	viewport.transparent_bg = transparent
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var rect := ColorRect.new()
	rect.color = PANEL_COLOR
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(rect)
	add_child(viewport)
	return viewport


func _make_panel(transparent: bool) -> GXDKUI2Din3D:
	var ui := GXDKUI2Din3D.new()
	ui.display_viewport = _make_viewport(transparent)
	ui.display_size = Vector2(1.0, 0.5)
	add_child(ui)
	ui.global_position = PANEL
	return ui


func _free_panel(ui: GXDKUI2Din3D) -> void:
	ui.display_viewport.queue_free()
	ui.queue_free()
	await Bench.process_frames(get_tree(), 2)


func _display_material(ui: GXDKUI2Din3D) -> Material:
	var display := ui.find_children("*", "MeshInstance3D", true, false)
	return (display[0] as MeshInstance3D).material_override if not display.is_empty() else null


# 1. Off by default: the generated shader is as before.
func _test_panel_defaults() -> void:
	var ui := _make_panel(false)
	await Bench.process_frames(get_tree(), 2)
	var material := _display_material(ui) as ShaderMaterial
	if not material:
		_failures.append("default panel: no ShaderMaterial on the display")
	else:
		if ui.always_on_top or ui.render_priority != 0:
			_failures.append("default panel: always_on_top or render_priority not off/0")
		var code := material.shader.code
		if code.contains("depth_test_disabled") or code.contains("ALPHA"):
			_failures.append("default panel: the shader changed (depth test off or ALPHA)")
		if material.render_priority != 0:
			_failures.append("default panel: material render priority %d (expected 0)"
				% material.render_priority)
	await _free_panel(ui)


# 2. On, every combination of transparent background, unshaded and filtering.
func _test_panel_variants() -> void:
	for transparent: bool in [false, true]:
		for unshaded: bool in [true, false]:
			for linear: bool in [true, false]:
				var label := "panel (transparent_bg %s, unshaded %s, linear %s)" \
						% [transparent, unshaded, linear]
				var ui := _make_panel(transparent)
				ui.unshaded = unshaded
				ui.linear_filtering = linear
				ui.always_on_top = true
				ui.render_priority = 5
				await Bench.process_frames(get_tree(), 2)
				var material := _display_material(ui) as ShaderMaterial
				var code := material.shader.code if material else ""
				if not code.contains("depth_test_disabled"):
					_failures.append(label + ": no depth_test_disabled")
				if not code.contains("ALPHA = "):
					_failures.append(label + ": no ALPHA write (it would stay in the opaque pass)")
				if code.contains("unshaded") != unshaded:
					_failures.append(label + ": unshaded lost")
				if not code.contains("filter_linear" if linear else "filter_nearest"):
					_failures.append(label + ": filter lost")
				if material and material.render_priority != 5:
					_failures.append(label + ": render priority %d (expected 5)" % material.render_priority)
				# Turned off again: back to the plain shader.
				ui.always_on_top = false
				code = material.shader.code if material else ""
				var alpha_left := not transparent and code.contains("ALPHA")
				if code.contains("depth_test_disabled") or alpha_left:
					_failures.append(label + ": turning it off does not restore the shader")
				await _free_panel(ui)


# 3. A custom material wins.
func _test_custom_material() -> void:
	var custom := StandardMaterial3D.new()
	var ui := GXDKUI2Din3D.new()
	ui.custom_material = custom
	ui.always_on_top = true
	ui.render_priority = 7
	add_child(ui)
	await Bench.process_frames(get_tree(), 2)
	if _display_material(ui) != custom:
		_failures.append("custom material: the display does not use it")
	if custom.no_depth_test or custom.render_priority != 0:
		_failures.append("custom material: it was changed")
	ui.queue_free()
	await Bench.process_frames(get_tree(), 2)


func _pointer_materials(pointer: GXDKPointer) -> Array[ShaderMaterial]:
	var result: Array[ShaderMaterial] = []
	for mesh: MeshInstance3D in pointer.find_children("*", "MeshInstance3D", true, false):
		result.append(mesh.mesh.surface_get_material(0) as ShaderMaterial)
	return result


# 4. Pointer: laser and target without depth test, after the panel.
func _test_pointer() -> void:
	var origin := XROrigin3D.new()
	add_child(origin)
	var hand := Node3D.new()
	origin.add_child(hand)
	var pointer := GXDKPointer.new()
	hand.add_child(pointer)
	await Bench.process_frames(get_tree(), 2)
	var materials := _pointer_materials(pointer)
	if materials.size() != 2:
		_failures.append("pointer: %d meshes (expected laser and target)" % materials.size())
	for material in materials:
		if material.shader.code.contains("depth_test_disabled") or material.render_priority != 0:
			_failures.append("pointer off: %s changed" % material.shader.resource_path)
	var originals: Array[Shader] = []
	for material in materials:
		originals.append(material.shader)
	var panel := GXDKUI2Din3D.new()
	panel.always_on_top = true
	pointer.laser_on_top = true
	for material in materials:
		if not material.shader.code.contains("depth_test_disabled"):
			_failures.append("pointer on: %s keeps the depth test" % material.shader.resource_path)
		if material.render_priority <= panel.render_priority:
			_failures.append("pointer on: priority %d not above the panel's %d"
				% [material.render_priority, panel.render_priority])
		if material.get_shader_parameter("albedo") != pointer.color:
			_failures.append("pointer on: colour lost")
	pointer.laser_on_top = false
	for i in materials.size():
		if materials[i].shader != originals[i] or materials[i].render_priority != 0:
			_failures.append("pointer off again: shader or priority not restored")
	panel.free()
	var touch := GXDKFingertipTouch.new()
	if not "laser_on_top" in touch or not "laser_render_priority" in touch:
		_failures.append("GXDKFingertipTouch does not inherit laser_on_top")
	touch.free()
	origin.queue_free()
	await Bench.process_frames(get_tree(), 2)


func _centre_color() -> Color:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	return image.get_pixel(image.get_width() / 2, image.get_height() / 2)


func _close(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.15 and absf(a.g - b.g) < 0.15 and absf(a.b - b.b) < 0.15


# 5. With a window: a wall in front of the panel.
func _test_render() -> void:
	var folder := Bench.arg_str(0, "")
	var camera := Bench.desktop_camera(self)
	Bench.look_from(camera, EYES, PANEL)
	var light := DirectionalLight3D.new()
	add_child(light)
	var wall := Bench.box_mesh(Vector3(3, 3, 0.1), WALL_COLOR)
	add_child(wall)
	wall.global_position = WALL
	var ui := _make_panel(false)
	await Bench.process_frames(get_tree(), 5)
	var off := await _centre_color()
	if folder:
		await Bench.capture(get_tree(), folder, "ui_on_top_off")
	ui.always_on_top = true
	await Bench.process_frames(get_tree(), 5)
	var on := await _centre_color()
	if folder:
		await Bench.capture(get_tree(), folder, "ui_on_top_on")
	if _close(off, PANEL_COLOR):
		_failures.append("render: the panel shows through the wall with the option off (%s)" % off)
	if not _close(on, PANEL_COLOR):
		_failures.append("render: the panel does not show over the wall (%s)" % on)
	print("ui_on_top render: off %s, on %s" % [off, on])
	await _free_panel(ui)
