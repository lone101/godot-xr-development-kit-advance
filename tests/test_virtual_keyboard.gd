#-------------------------------------------------------------------------------
# test_virtual_keyboard.gd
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

## Headless test of [GXDKVirtualKeyboard] and [GXDKVirtualKeyboard3D] (fork issue #23), with the
## GXDK right hand and a [GXDKPointer] on a fake controller, and a form in its own viewport:[br]
## 1. Focusing a [LineEdit] opens the keyboard on it; a trigger click on the "h" key types it and
## the field keeps the focus.[br]
## 2. Shift capitalises one key (ñ → Ñ), accented letters, backspace, and Enter submits (the
## keyboard's and the [LineEdit]'s [code]text_submitted[/code]) and closes it, out of the physics.
## [br]
## 3. In a [TextEdit], Enter inserts a new line and Cancel puts back the text and closes it.[br]
## 4. The number pad has only digits and types a code.[br]
## 5. [member GXDKVirtualKeyboard3D.follow_player] places it in front of the followed node, facing
## it, and follows it when it turns; under an XR origin turned onto a wall it uses the player's
## up.
## Usage: [code]res://tests/test_virtual_keyboard.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const KB := preload(
	"res://addons/gxdk_advance/components/ui/keyboard/gxdk_virtual_keyboard.gd")

const HAND := Vector3(0.25, 1.2, -0.1)

var _tracker: XRControllerTracker
var _origin: Node3D
var _pointer: GXDKPointer
var _kb3d: GXDKVirtualKeyboard3D
var _kb: GXDKVirtualKeyboard
var _name: LineEdit
var _notes: TextEdit
var _code: LineEdit
var _failures: Array[String] = []
var _events: Array[String] = []
var _changes := [0]
# [pose, trigger].
var _input := [Transform3D(Basis.looking_at(Vector3.FORWARD, Vector3.UP), HAND), 0.0]


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.35, 0.35, 0.38))
	Bench.desktop_camera(self)
	var player := Bench.make_player(0)
	var hand := player.get_node("XROrigin3D/RightCollisionHand")
	_pointer = GXDKPointer.new()
	hand.add_child(_pointer)
	add_child(player)
	_origin = player.get_node("XROrigin3D")
	_tracker = XRControllerTracker.new()
	_tracker.name = &"right_hand"
	_tracker.hand = XRPositionalTracker.TRACKER_HAND_RIGHT
	_apply_input()
	XRServer.add_tracker(_tracker)
	_make_form()
	_kb3d = GXDKVirtualKeyboard3D.new()
	_kb3d.open_on_start = false
	add_child(_kb3d)
	_kb = _kb3d.get_keyboard()
	_kb.text_submitted.connect(func(text: String) -> void: _events.append("submitted " + text))
	_kb.cancelled.connect(func() -> void: _events.append("cancelled"))
	_name.text_submitted.connect(func(text: String) -> void: _events.append("line " + text))
	_name.text_changed.connect(func(_text: String) -> void: _changes[0] += 1)
	await _frames(30)
	await _test_pointer()
	await _test_keys()
	await _test_text_edit()
	await _test_number_pad()
	await _test_follow()
	Bench.finish(get_tree(), "virtual_keyboard", _failures)


# 1. Focus opens it; a click with the pointer types.
func _test_pointer() -> void:
	var closed := [_kb3d.is_open(), _kb3d.visible]
	_name.grab_focus()
	await _frames(5)
	var opened := [_kb3d.is_open(), _kb.target == _name]
	await _aim_key("h")
	_input[1] = 1.0
	await _frames(5)
	_input[1] = 0.0
	await _frames(5)
	var button := _kb.get_key_button("h")
	print("pointer: closed [open, visible] %s; focused [open, target] %s; clicked 'h': '%s', "
		% [closed, opened, _name.text] + "field focused %s, key focus mode %d, %d text_changed"
		% [_name.has_focus(), button.focus_mode, _changes[0]])
	if closed != [false, false]:
		_failures.append("pointer: with open_on_start off it is %s" % [closed])
	if opened != [true, true]:
		_failures.append("pointer: focusing the LineEdit gives [open, target] %s" % [opened])
	if _name.text != "h":
		_failures.append("pointer: clicking 'h' gives '%s'" % _name.text)
	if not _name.has_focus() or button.focus_mode != Control.FOCUS_NONE:
		_failures.append("pointer: the field loses the focus or the key can take it")
	if _changes[0] < 1:
		_failures.append("pointer: the LineEdit does not emit text_changed")


# 2. Shift, accents, backspace and Enter.
func _test_keys() -> void:
	_events.clear()
	_kb.press_key(KB.SHIFT)
	var shift_label := _kb.get_key_button("ñ").text
	_kb.press_key("ñ")
	var shift_after := _kb.is_shift_on()
	_kb.press_key("á")
	var typed := _name.text
	_kb.press_key(KB.BACKSPACE)
	var erased := _name.text
	_kb.press_key(KB.ENTER)
	await _frames(5)
	var after := [_kb3d.is_open(), _kb3d.visible, _kb3d.get_panel().process_mode]
	print("keys: shift label '%s', typed '%s' (shift after %s), erased '%s', events %s, "
		% [shift_label, typed, shift_after, erased, _events] + "after Enter [open, visible, "
		+ "panel process mode] %s" % [after])
	if shift_label != "Ñ" or typed != "hÑá" or shift_after:
		_failures.append("keys: shift label '%s', typed '%s', shift still on %s" % [shift_label,
			typed, shift_after])
	if erased != "hÑ":
		_failures.append("keys: backspace gives '%s'" % erased)
	if _events != ["line hÑ", "submitted hÑ"]:
		_failures.append("keys: Enter gives %s" % [_events])
	if after != [false, false, Node.PROCESS_MODE_DISABLED]:
		_failures.append("keys: after Enter [open, visible, panel] %s" % [after])


# 3. TextEdit: Enter is a new line, Cancel restores.
func _test_text_edit() -> void:
	_events.clear()
	_notes.grab_focus()
	await _frames(5)
	var opened := [_kb3d.is_open(), _kb.target == _notes]
	_notes.set_caret_column(_notes.text.length())
	_kb.press_key("x")
	_kb.press_key(KB.ENTER)
	_kb.press_key("y")
	var typed := _notes.text
	var still_open := _kb3d.is_open()
	_kb.press_key(KB.CANCEL)
	await _frames(5)
	print("text edit: opened %s, typed %s, open after Enter %s, after Cancel '%s' open %s, events %s"
		% [opened, JSON.stringify(typed), still_open, _notes.text, _kb3d.is_open(), _events])
	if opened != [true, true] or typed != "abcx\ny" or not still_open:
		_failures.append("text edit: opened %s, typed %s, open after Enter %s" % [opened,
			JSON.stringify(typed), still_open])
	if _notes.text != "abc" or _kb3d.is_open() or _events != ["cancelled"]:
		_failures.append("text edit: Cancel gives '%s', open %s, events %s" % [_notes.text,
			_kb3d.is_open(), _events])


# 4. The number pad.
func _test_number_pad() -> void:
	var full_width := _kb3d.get_panel().display_size.x
	_kb3d.mode = KB.Mode.NUMBER_PAD
	_code.grab_focus()
	await _frames(5)
	var keys := Array(_kb.get_keys())
	keys.sort()
	_kb.press_key("1")
	_kb.press_key("2")
	var pad_width := _kb3d.get_panel().display_size.x
	print("number pad: keys %s, code '%s', width %.2f m (full %.2f m)" % [keys, _code.text,
		pad_width, full_width])
	var expected := ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", KB.BACKSPACE, KB.CANCEL,
		KB.ENTER]
	expected.sort()
	if keys != expected:
		_failures.append("number pad: keys %s" % [keys])
	if _code.text != "12":
		_failures.append("number pad: typed '%s'" % _code.text)
	if pad_width >= full_width * 0.5:
		_failures.append("number pad: %.2f m wide (full %.2f m)" % [pad_width, full_width])
	_kb3d.close()
	_kb3d.mode = KB.Mode.FULL


# 5. Following the player.
func _test_follow() -> void:
	var head := Node3D.new()
	add_child(head)
	head.global_transform = Transform3D(Basis(), Vector3(0, 1.6, 0))
	_kb3d.follow_target = head
	_kb3d.follow_player = true
	_kb3d.open()
	await _frames(5)
	var front := _kb3d.global_position
	var facing := _kb3d.global_basis.z.dot((head.global_position - front).normalized())
	head.rotate_y(PI * 0.5)
	await _frames(90)
	var turned := _kb3d.global_position
	print("follow: in front at %s (facing %.2f), turned to %s" % [front, facing, turned])
	if front.distance_to(Vector3(0, 1.3, -0.45)) > 0.01 or facing < 0.9:
		_failures.append("follow: placed at %s facing %.2f" % [front, facing])
	if turned.distance_to(Vector3(-0.45, 1.3, 0)) > 0.03:
		_failures.append("follow: after turning the head it is at %s" % turned)
	_kb3d.close()
	# On a wall (P27): the player's origin is turned over, its up is world +X.
	var origin := XROrigin3D.new()
	add_child(origin)
	origin.global_transform = Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3.ZERO)
	var wall_head := Node3D.new()
	origin.add_child(wall_head)
	wall_head.position = Vector3(0, 1.6, 0)
	_kb3d.follow_target = wall_head
	_kb3d.open()
	await _frames(5)
	var on_wall := _kb3d.global_position
	# Tilted towards the head like on the floor (0.83 with the default drop), not along world up.
	var upright := _kb3d.global_basis.y.normalized().dot(Vector3.RIGHT)
	print("follow on a wall: at %s, up along the player's %.2f" % [on_wall, upright])
	if on_wall.distance_to(Vector3(1.3, 0, -0.45)) > 0.01 or upright < 0.75 \
			or absf(_kb3d.global_basis.y.normalized().y) > 0.01:
		_failures.append("follow on a wall: placed at %s, up along the player's %.2f"
				% [on_wall, upright])
	_kb3d.close()


# Puts the keyboard so that [param key]'s button is 0.8 m along the pointer's ray.
func _aim_key(key: String) -> void:
	await _frames(2)
	var button := _kb.get_key_button(key)
	var rect := button.get_global_rect()
	var pixels := Vector2(_kb3d.full_viewport_size)
	var size := _kb3d.get_panel().display_size
	var local := Vector3((rect.get_center().x / pixels.x - 0.5) * size.x,
		(0.5 - rect.get_center().y / pixels.y) * size.y, 0.0)
	var dir := -_pointer.global_basis.z.normalized()
	var facing := Basis.looking_at(dir, Vector3.UP)
	_kb3d.global_transform = Transform3D(facing, _pointer.global_position + dir * 0.8 - facing * local)
	await _frames(10)


func _make_form() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(400, 300)
	add_child(viewport)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(box)
	_name = LineEdit.new()
	box.add_child(_name)
	_notes = TextEdit.new()
	_notes.text = "abc"
	_notes.custom_minimum_size = Vector2(0, 100)
	box.add_child(_notes)
	_code = LineEdit.new()
	box.add_child(_code)


func _frames(frames: int) -> void:
	for i in frames:
		_apply_input()
		await get_tree().physics_frame


func _apply_input() -> void:
	Bench.set_grip_pose(_tracker, _origin, _input[0])
	_tracker.set_input(&"trigger", _input[1])
	_tracker.set_input(&"trigger_click", _input[1] > 0.5)
