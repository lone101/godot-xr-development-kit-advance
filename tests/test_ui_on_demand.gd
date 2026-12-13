#-------------------------------------------------------------------------------
# test_ui_on_demand.gd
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

## Test of the 2D-in-3D panels' rendering on demand and shared shader (patch P46, fork issue #88,
## KIT-52):[br]
## 1. A [GXDKFrameLimitedSubViewport] without
## [member GXDKFrameLimitedSubViewport.update_on_change] (the default) still renders at
## [member GXDKFrameLimitedSubViewport.target_fps] with nothing changing; with it, it renders
## nothing and stops processing.[br]
## 2. On change it renders after a text change, a hover and a press forwarded as the panel's area
## does, a press that changes nothing it can see (the area asks), a tween, a resize, a child added
## or removed and [method GXDKFrameLimitedSubViewport.request_update], never more than
## [member GXDKFrameLimitedSubViewport.target_fps] times a second, and nothing with
## [code]target_fps = 0[/code].[br]
## 3. Panels with the same settings share one [Shader]; [member GXDKUI2Din3D.always_on_top] and
## a transparent background give other ones, and turning the option off gives the shared one back.
## [br]
## 4. The size of the viewport reaches the panel through its signal, and the panel does not
## process with a custom material.[br]
## 5. [GXDKVirtualKeyboard3D] renders on change: nothing while idle, and a key pressed through its
## panel renders it.
## It prints the renders a second of an idle panel and the shaders of N panels.
## Usage: [code]res://tests/test_ui_on_demand.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const ON_CHANGE := true
const CONTINUOUS := false
const PANELS := 10

var _failures: Array[String] = []


func _ready() -> void:
	await _test_idle()
	await _test_changes()
	await _test_limits()
	await _test_shared_shader()
	await _test_size_signal()
	await _test_keyboard()
	Bench.finish(get_tree(), "ui_on_demand", _failures)


# A panel showing a frame-limited viewport with a label, a button and a free rectangle.
class Setup:
	var viewport: GXDKFrameLimitedSubViewport
	var panel: GXDKUI2Din3D
	var label: Label
	var button: Button
	var rect: ColorRect


func _make(mode: bool, fps: int) -> Setup:
	var s := Setup.new()
	s.viewport = GXDKFrameLimitedSubViewport.new()
	s.viewport.size = Vector2i(256, 128)
	s.viewport.update_on_change = mode
	s.viewport.target_fps = fps
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	s.viewport.add_child(box)
	s.label = Label.new()
	s.label.text = "label"
	box.add_child(s.label)
	s.button = Button.new()
	s.button.text = "button"
	s.button.custom_minimum_size = Vector2(256, 40)
	box.add_child(s.button)
	s.rect = ColorRect.new()
	s.rect.size = Vector2(10, 10)
	s.viewport.add_child(s.rect)
	add_child(s.viewport)
	s.panel = GXDKUI2Din3D.new()
	s.panel.display_viewport = s.viewport
	s.panel.display_size = Vector2(1.0, 0.5)
	add_child(s.panel)
	return s


func _free(s: Setup) -> void:
	s.panel.queue_free()
	s.viewport.queue_free()
	await Bench.process_frames(get_tree(), 2)


# Renders the viewport asks for in [param frames] frames.
func _count(s: Setup, frames: int, each := Callable()) -> int:
	var before := s.viewport._update_requests
	for i in frames:
		if each.is_valid():
			each.call(i)
		await get_tree().process_frame
	return s.viewport._update_requests - before


# Sends a pointer event to the panel's area, as a GXDKPointer does.
func _pointer(s: Setup, event: GXDKPointer.PointerEvent, pixel: Vector2) -> void:
	var size := Vector2(s.viewport.size)
	var local := Vector3((pixel.x / size.x - 0.5) * s.panel.display_size.x,
		(0.5 - pixel.y / size.y) * s.panel.display_size.y, 0.0)
	event.pointing_at = s.panel.to_global(local)
	if event is GXDKPointer.MovedEvent:
		(event as GXDKPointer.MovedEvent).was_pointing_at = event.pointing_at
	s.panel._area._xr_pointer_input(event)


# 1. Idle: continuous keeps rendering, on change does not.
func _test_idle() -> void:
	var frames := Bench.seconds_to_frames(2.0)
	var counts := {}
	for mode: bool in [CONTINUOUS, ON_CHANGE]:
		var s := _make(mode, 30)
		await _count(s, 10)
		var n := await _count(s, frames)
		counts[mode] = n
		if mode == CONTINUOUS and (n < 40 or n > 61):
			_failures.append("continuous at 30 fps: %d renders in 2 s (expected ~60)" % n)
		if mode == ON_CHANGE:
			if n != 0:
				_failures.append("on change: an idle panel rendered %d times in 2 s" % n)
			if s.viewport.is_processing():
				_failures.append("on change: an idle viewport still processes")
		await _free(s)
	print("Idle panel, renders a second at target_fps 30: continuous %.1f, on change %.1f"
		% [counts[CONTINUOUS] / 2.0, counts[ON_CHANGE] / 2.0])


# 2. What makes an on-change viewport render.
func _test_changes() -> void:
	var s := _make(ON_CHANGE, 30)
	await _count(s, 10)
	var n := await _count(s, 10, func(i: int) -> void:
		if i == 0:
			s.label.text = "changed")
	if n < 1 or n > 2:
		_failures.append("text change: %d renders (expected 1-2)" % n)
	if await _count(s, 10) != 0:
		_failures.append("text change: still rendering afterwards")

	var focus := GXDKPointer.GainedFocusEvent.new()
	_pointer(s, focus, Vector2(5, 5))
	var center := s.button.get_global_rect().get_center()
	n = await _count(s, 10, func(i: int) -> void:
		if i == 0:
			_pointer(s, GXDKPointer.MovedEvent.new(), center))
	if n < 1:
		_failures.append("hover over the button through the area: no render")
	if not s.button.is_hovered():
		_failures.append("hover over the button through the area: the button is not hovered")
	n = await _count(s, 10, func(i: int) -> void:
		if i == 0:
			var press := GXDKPointer.PressedEvent.new()
			press.pressed = true
			_pointer(s, press, center))
	if n < 1 or s.button.get_draw_mode() != BaseButton.DRAW_PRESSED:
		_failures.append("press on the button through the area: %d renders, draw mode %d"
			% [n, s.button.get_draw_mode()])
	await _count(s, 10, func(i: int) -> void:
		if i == 0:
			_pointer(s, GXDKPointer.ReleasedEvent.new(), center))
	# A press on the label changes nothing the viewport sees: the area asks for the render.
	var on_label := s.label.get_global_rect().get_center()
	await _count(s, 10, func(i: int) -> void:
		if i == 0:
			_pointer(s, GXDKPointer.MovedEvent.new(), on_label)
			s.button.release_focus())
	for event: GXDKPointer.PointerEvent in [GXDKPointer.PressedEvent.new(),
			GXDKPointer.ReleasedEvent.new()]:
		n = await _count(s, 10, func(i: int) -> void:
			if i == 0:
				_pointer(s, event, on_label))
		if n != 1:
			_failures.append("%s on the label (nothing redraws): %d renders (expected 1, the area's)"
				% ["press" if event is GXDKPointer.PressedEvent else "release", n])

	n = await _count(s, 10, func(i: int) -> void:
		if i == 0:
			s.viewport.request_update())
	if n != 1:
		_failures.append("request_update(): %d renders (expected 1)" % n)

	var frames := Bench.seconds_to_frames(1.0)
	var tween := create_tween()
	tween.tween_property(s.rect, "position", Vector2(100, 50), 1.0)
	n = await _count(s, frames + 5)
	if n < 25 or n > 32:
		_failures.append("tween of a rectangle for 1 s at 30 fps: %d renders (expected ~30)" % n)
	if await _count(s, 10) != 0:
		_failures.append("tween: still rendering after it ended")

	n = await _count(s, 10, func(i: int) -> void:
		if i == 0:
			s.viewport.size = Vector2i(300, 150))
	if n < 1:
		_failures.append("resize: no render")
	var extra := Label.new()
	n = await _count(s, 10, func(i: int) -> void:
		if i == 0:
			s.viewport.add_child(extra))
	if n < 1:
		_failures.append("child added: no render")
	n = await _count(s, 10, func(i: int) -> void:
		if i == 0:
			s.viewport.remove_child(extra))
	if n < 1:
		_failures.append("child removed: no render")
	n = await _count(s, 10, func(i: int) -> void:
		if i == 0:
			extra.text = "away")
	if n != 0:
		_failures.append("a removed child still makes it render (%d)" % n)
	extra.free()
	n = await _count(s, 10, func(i: int) -> void:
		if i == 0:
			s.rect.visible = false)
	if n < 1:
		_failures.append("hiding a child: no render")

	# Back to continuous: it renders again without changes.
	s.viewport.update_on_change = false
	n = await _count(s, 30)
	if n < 10:
		_failures.append("back to continuous: %d renders in 30 frames" % n)
	await _free(s)


# 2. The limit: never more than target_fps a second; -1 is at most one a frame; 0 never.
func _test_limits() -> void:
	var s := _make(ON_CHANGE, 10)
	await _count(s, 10)
	var frames := Bench.seconds_to_frames(1.0)
	var n := await _count(s, frames, func(i: int) -> void:
		s.label.text = str(i))
	if n < 8 or n > 11:
		_failures.append("a change every frame at 10 fps: %d renders in 1 s" % n)
	await _count(s, 10)
	s.viewport.target_fps = -1
	await _count(s, 10)
	n = await _count(s, 30, func(i: int) -> void:
		s.label.text = "x" + str(i))
	if n < 28 or n > 31:
		_failures.append("a change every frame without a limit: %d renders in 30 frames" % n)
	await _count(s, 10)
	s.viewport.target_fps = 0
	n = await _count(s, 30, func(i: int) -> void:
		s.label.text = "y" + str(i))
	if n != 0:
		_failures.append("target_fps 0: %d renders" % n)
	await _free(s)


# 3. One Shader for every panel with the same settings.
func _test_shared_shader() -> void:
	var panels: Array[GXDKUI2Din3D] = []
	for i in PANELS:
		var viewport := SubViewport.new()
		viewport.size = Vector2i(64, 32)
		add_child(viewport)
		var panel := GXDKUI2Din3D.new()
		panel.display_viewport = viewport
		add_child(panel)
		panels.push_back(panel)
	await Bench.process_frames(get_tree(), 2)
	var shaders := {}
	var materials := {}
	for panel in panels:
		shaders[panel._material.shader] = true
		materials[panel._material] = true
	print("Shaders for %d panels with the same settings: %d (materials: %d)"
		% [PANELS, shaders.size(), materials.size()])
	if shaders.size() != 1:
		_failures.append("%d identical panels: %d shaders (expected 1)" % [PANELS, shaders.size()])
	if materials.size() != PANELS:
		_failures.append("%d panels: %d materials (each needs its own)" % [PANELS, materials.size()])
	var shared: Shader = panels[0]._material.shader
	panels[1].always_on_top = true
	if panels[1]._material.shader == shared:
		_failures.append("always_on_top shares the default panels' shader")
	if not panels[1]._material.shader.code.contains("depth_test_disabled"):
		_failures.append("always_on_top: its shader has no depth_test_disabled")
	if not panels[2]._material.shader.code == shared.code \
			or panels[2]._material.shader.code.contains("depth_test_disabled"):
		_failures.append("always_on_top on one panel changed another panel's shader")
	panels[3].always_on_top = true
	if panels[3]._material.shader != panels[1]._material.shader:
		_failures.append("two always_on_top panels do not share their shader")
	panels[1].always_on_top = false
	if panels[1]._material.shader != shared:
		_failures.append("always_on_top off again: not back to the shared shader")
	panels[4].display_viewport.transparent_bg = true
	await Bench.process_frames(get_tree(), 2)
	if panels[4]._material.shader == shared or not panels[4]._material.shader.code.contains("ALPHA"):
		_failures.append("a transparent background shares the opaque shader")
	panels[5].linear_filtering = false
	if panels[5]._material.shader == shared:
		_failures.append("nearest filtering shares the linear shader")
	for panel in panels:
		panel.display_viewport.queue_free()
		panel.queue_free()
	await Bench.process_frames(get_tree(), 2)


# 4. The viewport's size arrives with its signal; no processing with a custom material.
func _test_size_signal() -> void:
	var s := _make(CONTINUOUS, 30)
	await Bench.process_frames(get_tree(), 2)
	s.viewport.size = Vector2i(400, 100)
	if s.panel._viewport_size != Vector2i(400, 100):
		_failures.append("the panel did not get the new size at once (%s)" % s.panel._viewport_size)
	s.panel.display_subrect = Rect2i(0, 0, 200, 50)
	s.viewport.size = Vector2i(800, 100)
	var scale: Vector2 = s.panel._material.get_shader_parameter("uv_scale")
	if not scale.is_equal_approx(Vector2(0.25, 0.5)):
		_failures.append("subrect after a resize: uv_scale %s (expected (0.25, 0.5))" % scale)
	if not s.panel.is_processing():
		_failures.append("the panel does not process (it follows transparent_bg)")
	s.panel.custom_material = StandardMaterial3D.new()
	if s.panel.is_processing():
		_failures.append("the panel processes with a custom material")
	await _free(s)


# 5. The virtual keyboard renders on change.
func _test_keyboard() -> void:
	var kb3d := GXDKVirtualKeyboard3D.new()
	add_child(kb3d)
	await Bench.process_frames(get_tree(), 10)
	var viewport := kb3d.get_panel().display_viewport as GXDKFrameLimitedSubViewport
	if not viewport or not viewport.update_on_change:
		_failures.append("keyboard: its viewport does not render on change")
		kb3d.queue_free()
		return
	var before := viewport._update_requests
	await Bench.process_frames(get_tree(), 60)
	if viewport._update_requests != before:
		_failures.append("keyboard: %d renders while idle" % (viewport._update_requests - before))
	var s := Setup.new()
	s.viewport = viewport
	s.panel = kb3d.get_panel()
	var key := kb3d.get_keyboard().get_key_button("a")
	var center := key.get_global_rect().get_center()
	_pointer(s, GXDKPointer.GainedFocusEvent.new(), center)
	var n := await _count(s, 10, func(i: int) -> void:
		if i == 0:
			_pointer(s, GXDKPointer.MovedEvent.new(), center)
		elif i == 2:
			_pointer(s, GXDKPointer.PressedEvent.new(), center)
		elif i == 4:
			_pointer(s, GXDKPointer.ReleasedEvent.new(), center))
	if n < 2:
		_failures.append("keyboard: a key hovered, pressed and released rendered %d times" % n)
	kb3d.queue_free()
	await Bench.process_frames(get_tree(), 2)
