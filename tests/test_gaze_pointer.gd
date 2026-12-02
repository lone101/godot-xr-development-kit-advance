#-------------------------------------------------------------------------------
# test_gaze_pointer.gd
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

## Headless test of [GXDKGazePointer] (fork issue #36): a head (a [Node3D] under an
## [XROrigin3D], moved by the test) with the gaze pointer, a [GXDKUI2Din3D] with a button, a body
## with [code]_xr_dwell_selected[/code], a body in [constant GXDKGazePointer.SELECTABLE_GROUP], a
## [GXDKPressButton] and a wall behind them all:[br]
## 1. Looking at the panel's button: halfway it is not pressed and the ring shows the progress;
## after [member GXDKGazePointer.dwell_time] it is clicked once, and staying does not click again.
## [br]
## 2. Wandering within [member GXDKGazePointer.dwell_tolerance] keeps the dwell; looking at the wall
## hides the ring; looking away early cancels it ([signal GXDKGazePointer.dwell_cancelled]), and
## looking back selects again.[br]
## 3. The body with the method, the grouped body and the press button are selected.[br]
## 4. A fake eye tracker ([code]/user/eyes_ext[/code]) wins over the head: the head looks at the
## wall, the eyes at the method body, which is selected; with
## [member GXDKGazePointer.use_eye_tracking] off, or without the tracker, the head is used.
## Usage: [code]res://tests/test_gaze_pointer.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")

const DWELL := 0.6
const EYES := Vector3(0, 1.6, 0)
const PANEL := Vector3(0, 1.6, -2.0)
const METHOD := Vector3(1.0, 1.6, -2.0)
const GROUPED := Vector3(-1.0, 1.6, -2.0)
const PRESS := Vector3(0, 1.0, -1.5)
const WALL := Vector3(0, 2.5, -3.0)


## A body that records the dwell selections.
class DwellBody:
	extends StaticBody3D

	var selected: Array = []

	func _xr_dwell_selected(pointer: Node, point: Vector3) -> void:
		selected.append([pointer, point])


var _origin: XROrigin3D
var _head: Node3D
var _gaze: GXDKGazePointer
var _clicks: int = 0
var _presses: int = 0
var _events: Array[String] = []
var _failures: Array[String] = []


func _ready() -> void:
	Bench.add_environment(self)
	_origin = XROrigin3D.new()
	add_child(_origin)
	_head = Node3D.new()
	_origin.add_child(_head)
	_head.position = EYES
	_gaze = GXDKGazePointer.new()
	_gaze.dwell_time = DWELL
	_head.add_child(_gaze)
	_gaze.dwell_started.connect(func(t: Node, _p: Vector3) -> void:
		_events.append("started %s" % t.name))
	_gaze.dwell_cancelled.connect(func(t: Node) -> void: _events.append("cancelled %s" % t.name))
	_gaze.dwell_selected.connect(func(t: Node, _p: Vector3) -> void:
		_events.append("selected %s" % t.name))
	Bench.add_box(self, WALL, Vector3(6, 5, 0.1), Color(0.4, 0.4, 0.42))
	await _make_panel()
	var method := DwellBody.new()
	method.name = "Method"
	_add_shape(method, METHOD)
	var grouped := StaticBody3D.new()
	grouped.name = "Grouped"
	grouped.add_to_group(GXDKGazePointer.SELECTABLE_GROUP)
	_add_shape(grouped, GROUPED)
	var button := GXDKPressButton.new()
	button.name = "Press"
	button.size = Vector2(0.1, 0.1)
	button.stop_size = Vector2(0.08, 0.08)
	add_child(button)
	# Its top (+Y) towards the eyes.
	var up := (EYES - PRESS).normalized()
	var side := up.cross(Vector3.RIGHT).normalized()
	button.global_transform = Transform3D(Basis(up.cross(side), up, side), PRESS)
	button.pressed.connect(func(_by: Node3D) -> void: _presses += 1)
	await _frames(10)
	await _test_panel()
	await _test_wander_and_cancel()
	await _test_targets(method, button)
	await _test_eyes(method)
	Bench.finish(get_tree(), "gaze_pointer", _failures)


# 1. Dwelling on the panel's button.
func _test_panel() -> void:
	_look_at(WALL + Vector3(2, 0, 0))
	await _wait(0.2)
	_events.clear()
	_look_at(PANEL)
	await _wait(DWELL * 0.5)
	var halfway := [_clicks, _gaze.get_dwell_progress(), _gaze._ring.visible,
		_gaze._ring_material.get_shader_parameter("progress")]
	var ring_distance := _gaze._ring.global_position.distance_to(PANEL)
	await _wait(DWELL * 0.8)
	var clicked := _clicks
	await _wait(DWELL * 1.2)
	var events := _events.duplicate()
	print("panel: halfway [clicks, progress, ring, ring progress] %s %.3f m from the point; "
		% [halfway, ring_distance] + "clicks %d, then %d; events %s" % [clicked, _clicks, events])
	if halfway[0] != 0 or halfway[1] < 0.2 or halfway[1] > 0.85 or not halfway[2] \
			or absf(halfway[3] - halfway[1]) > 0.2 or ring_distance > 0.05:
		_failures.append("panel: halfway %s, ring %.3f m away" % [halfway, ring_distance])
	if clicked != 1 or _clicks != 1:
		_failures.append("panel: %d clicks after the dwell, %d after staying" % [clicked, _clicks])
	if events != ["started Area", "selected Area"]:
		_failures.append("panel: events %s" % [events])


# 2. Wandering, looking away and back.
func _test_wander_and_cancel() -> void:
	# Away to the wall, then back: a new dwell, wandering 1 degree on the way.
	_look_at(WALL + Vector3(2, 0, 0))
	await _wait(0.2)
	var ring_on_wall: bool = _gaze._ring.visible
	_events.clear()
	_look_at(PANEL)
	await _wait(DWELL * 0.5)
	_look_at(PANEL + Vector3(0.03, 0, 0))
	await _wait(DWELL * 0.8)
	var wandered := _clicks
	# Early look away: cancelled.
	_look_at(WALL + Vector3(2, 0, 0))
	await _wait(0.2)
	_look_at(PANEL + Vector3(0, 0.1, 0))
	await _wait(DWELL * 0.3)
	_look_at(WALL + Vector3(2, 0, 0))
	await _wait(DWELL * 1.2)
	var events := _events.duplicate()
	print("wander: ring on the wall %s, clicks %d, then %d; events %s" % [ring_on_wall, wandered,
		_clicks, events])
	if ring_on_wall:
		_failures.append("wander: the ring shows on the wall")
	if wandered != 2:
		_failures.append("wander: %d clicks after wandering 1 degree (expected 2)" % wandered)
	if _clicks != 2:
		_failures.append("wander: looking away early clicked (%d)" % _clicks)
	if events != ["started Area", "selected Area", "started Area", "cancelled Area"]:
		_failures.append("wander: events %s" % [events])


# 3. The body with the method, the grouped body and the press button.
func _test_targets(method: DwellBody, button: GXDKPressButton) -> void:
	_events.clear()
	for at: Vector3 in [METHOD, GROUPED, PRESS]:
		_look_at(at)
		await _wait(DWELL * 1.5)
	var events := _events.duplicate()
	var by_pointer: bool = not method.selected.is_empty() and method.selected[0][0] == _gaze
	print("targets: method %d (by the pointer %s), press button %d, events %s"
		% [method.selected.size(), by_pointer, _presses, events])
	if method.selected.size() != 1 or not by_pointer:
		_failures.append("targets: _xr_dwell_selected called %d times" % method.selected.size())
	if _presses != 1:
		_failures.append("targets: the press button was pressed %d times" % _presses)
	if events != ["started Method", "selected Method", "started Grouped", "selected Grouped",
			"started Press", "selected Press"]:
		_failures.append("targets: events %s (press button %s)" % [events, button.name])
	method.selected.clear()


# 4. The eye tracker wins over the head.
func _test_eyes(method: DwellBody) -> void:
	_look_at(WALL + Vector3(2, 0, 0))
	await _wait(0.2)
	var tracker := XRPositionalTracker.new()
	tracker.name = &"/user/eyes_ext"
	var eyes := Transform3D(Basis.looking_at(METHOD - EYES, Vector3.UP), EYES)
	tracker.set_pose(&"default", _origin.global_transform.affine_inverse() * eyes, Vector3(),
		Vector3(), XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	XRServer.add_tracker(tracker)
	await _wait(DWELL * 1.5)
	var with_eyes := [method.selected.size(), _gaze.is_using_eye_tracking()]
	_gaze.use_eye_tracking = false
	await _wait(0.2)
	var eyes_off := [_gaze.get_dwell_target(), _gaze.is_using_eye_tracking()]
	_gaze.use_eye_tracking = true
	XRServer.remove_tracker(tracker)
	await _wait(0.2)
	var removed := [_gaze.get_dwell_target(), _gaze.is_using_eye_tracking()]
	print("eyes: [selected, using eyes] %s; eye tracking off %s; tracker removed %s"
		% [with_eyes, eyes_off, removed])
	if with_eyes != [1, true]:
		_failures.append("eyes: with the eye tracker %s" % [with_eyes])
	if eyes_off != [null, false] or removed != [null, false]:
		_failures.append("eyes: off %s, removed %s (the head looks at the wall)" % [eyes_off,
			removed])


func _look_at(point: Vector3) -> void:
	_head.global_transform = Transform3D(Basis.looking_at(point - EYES, Vector3.UP), EYES)


func _add_shape(body: StaticBody3D, at: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.3, 0.3, 0.3)
	cs.shape = shape
	body.add_child(cs)
	body.add_child(Bench.box_mesh(shape.size, Color(0.3, 0.5, 0.8)))
	add_child(body)
	body.global_position = at


func _make_panel() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(200, 200)
	add_child(viewport)
	var button := Button.new()
	button.set_anchors_preset(Control.PRESET_FULL_RECT)
	button.pressed.connect(func() -> void: _clicks += 1)
	viewport.add_child(button)
	var panel := GXDKUI2Din3D.new()
	panel.display_viewport = viewport
	panel.display_size = Vector2(0.6, 0.6)
	add_child(panel)
	panel.global_position = PANEL
	await _frames(1)
	for child in panel.get_children(true):
		if child is Area3D:
			child.name = "Area"


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _frames(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
