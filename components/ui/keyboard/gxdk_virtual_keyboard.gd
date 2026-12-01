#-------------------------------------------------------------------------------
# gxdk_virtual_keyboard.gd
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
class_name GXDKVirtualKeyboard
extends PanelContainer

## A keyboard of buttons that types into the focused [LineEdit] or [TextEdit].
##
## Put it in the [SubViewport] of a [GXDKUI2Din3D] (or use [GXDKVirtualKeyboard3D], which builds
## that for you): its keys are [Button]s, so they work with the [GXDKPointer] and with the
## fingertip ([GXDKFingertipTouch]). The keys never take the focus, so the text field keeps it.
## [br][br]
## With [member auto_target], the keyboard types into the last [LineEdit] or [TextEdit] that
## gained the focus in any viewport of the tree; [member target] sets it by hand.[br]
## [member mode] picks the full layout ([member full_rows], with accented letters and ñ) or the
## compact number pad for codes ([member number_rows]). Each row is a string of keys separated by
## spaces; the special keys go between braces: [code]{shift}[/code], [code]{backspace}[/code],
## [code]{enter}[/code], [code]{cancel}[/code] and [code]{space}[/code].[br]
## Shift is one-shot: it capitalises the next key and turns itself off. Enter submits a
## [LineEdit] (its [signal LineEdit.text_submitted] too) and inserts a new line in a [TextEdit]
## unless [member enter_submits_text_edit]. Cancel puts back the text the field had when it got
## the target and emits [signal cancelled].

## Emitted when Enter submits the target's text.
signal text_submitted(text: String)

## Emitted when the Cancel key is pressed.
signal cancelled

## Emitted for every key, with its text or its special name ([code]{shift}[/code]…).
signal key_pressed(key: String)

## Emitted when the field the keys type into changes (null when there is none).
signal target_changed(field: Control)

## The layouts.
enum Mode {
	FULL, ## Letters, digits, accented letters and symbols.
	NUMBER_PAD, ## Digits only, for codes.
}

const SHIFT := "{shift}"
const BACKSPACE := "{backspace}"
const ENTER := "{enter}"
const CANCEL := "{cancel}"
const SPACE := "{space}"

## Which layout to show.
@export var mode: Mode = Mode.FULL:
	set(value):
		mode = value
		_rebuild()

## Rows of the full layout.
@export var full_rows: PackedStringArray = [
	"1 2 3 4 5 6 7 8 9 0 {backspace}",
	"q w e r t y u i o p",
	"a s d f g h j k l ñ",
	"{shift} z x c v b n m , . -",
	"á é í ó ú ü ç ¿ ? ¡ ! @",
	"{cancel} {space} {enter}",
]:
	set(value):
		full_rows = value
		_rebuild()

## Rows of the number pad.
@export var number_rows: PackedStringArray = [
	"1 2 3",
	"4 5 6",
	"7 8 9",
	"{cancel} 0 {backspace}",
	"{enter}",
]:
	set(value):
		number_rows = value
		_rebuild()

## Type into the last [LineEdit] or [TextEdit] that gained the focus.
@export var auto_target: bool = true

## The field the keys type into.
@export var target: Control:
	get:
		return _target
	set(value):
		set_target(value)

## Enter submits a [TextEdit] too, instead of inserting a new line.
@export var enter_submits_text_edit: bool = false

## Cancel puts back the text the target had when it became the target.
@export var restore_on_cancel: bool = true

## Height of the keys in pixels (the width comes from the row).
@export_range(16, 256, 1) var key_height: int = 56:
	set(value):
		key_height = value
		_rebuild()

## Font size of the keys.
@export_range(8, 128, 1) var font_size: int = 26:
	set(value):
		font_size = value
		_rebuild()

## Labels of the special keys.
@export var shift_text: String = "Shift"
@export var backspace_text: String = "Del"
@export var enter_text: String = "Enter"
@export var cancel_text: String = "Cancel"
@export var space_text: String = ""

var _target: Control
var _shift: bool = false
var _text_on_target: String = ""
var _buttons: Dictionary[String, Button] = {}
var _rows_box: VBoxContainer
var _watched: Array[Viewport] = []


## Sets the field the keys type into (a [LineEdit] or a [TextEdit], or null).
func set_target(control: Control) -> void:
	if control and not (control is LineEdit or control is TextEdit):
		push_warning("GXDKVirtualKeyboard: the target must be a LineEdit or a TextEdit")
		return
	var changed := control != _target
	_target = control
	_text_on_target = control.text if control else ""
	if changed:
		target_changed.emit(control)


## Presses [param key] as if its button were pressed: a character, or a special key
## ([constant SHIFT], [constant BACKSPACE], [constant ENTER], [constant CANCEL], [constant SPACE]).
func press_key(key: String) -> void:
	key_pressed.emit(key)
	match key:
		SHIFT:
			_shift = not _shift
			_update_labels()
		BACKSPACE:
			_backspace()
		ENTER:
			_enter()
		CANCEL:
			_cancel()
		SPACE:
			_insert(" ")
		_:
			_insert(key.to_upper() if _shift else key)
			if _shift:
				_shift = false
				_update_labels()


## The button of [param key] in the current layout (its lower-case text or its special name), or
## null.
func get_key_button(key: String) -> Button:
	return _buttons.get(key)


## The keys of the current layout.
func get_keys() -> PackedStringArray:
	return PackedStringArray(_buttons.keys())


## True while Shift is on (the next key goes in capitals).
func is_shift_on() -> bool:
	return _shift


func _ready() -> void:
	_rebuild()


func _enter_tree() -> void:
	if Engine.is_editor_hint():
		return
	get_tree().node_added.connect(_on_node_added)
	_watch(get_tree().root)
	for node in get_tree().root.find_children("*", "Viewport", true, false):
		_watch(node)


func _exit_tree() -> void:
	if Engine.is_editor_hint():
		return
	get_tree().node_added.disconnect(_on_node_added)
	for viewport in _watched:
		if is_instance_valid(viewport) and viewport.gui_focus_changed.is_connected(_on_focus_changed):
			viewport.gui_focus_changed.disconnect(_on_focus_changed)
	_watched.clear()


func _rebuild() -> void:
	if not is_inside_tree():
		return
	if _rows_box:
		remove_child(_rows_box)
		_rows_box.queue_free()
	_buttons.clear()
	_shift = false
	_rows_box = VBoxContainer.new()
	_rows_box.add_theme_constant_override("separation", 4)
	add_child(_rows_box, false, Node.INTERNAL_MODE_BACK)
	for row in (full_rows if mode == Mode.FULL else number_rows):
		var row_box := HBoxContainer.new()
		row_box.add_theme_constant_override("separation", 4)
		row_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_rows_box.add_child(row_box)
		for key in row.split(" ", false):
			row_box.add_child(_make_key(key))
	_update_labels()


func _make_key(key: String) -> Button:
	var button := Button.new()
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0, key_height)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", font_size)
	match key:
		SPACE:
			button.size_flags_stretch_ratio = 5.0
		SHIFT, BACKSPACE, ENTER, CANCEL:
			button.size_flags_stretch_ratio = 1.5
			if key == SHIFT:
				button.toggle_mode = true
	button.pressed.connect(press_key.bind(key))
	_buttons[key] = button
	return button


func _update_labels() -> void:
	for key: String in _buttons:
		var button: Button = _buttons[key]
		match key:
			SHIFT:
				button.text = shift_text
				button.set_pressed_no_signal(_shift)
			BACKSPACE:
				button.text = backspace_text
			ENTER:
				button.text = enter_text
			CANCEL:
				button.text = cancel_text
			SPACE:
				button.text = space_text
			_:
				button.text = key.to_upper() if _shift else key


func _editable_target() -> Control:
	if not is_instance_valid(target) or not target.is_inside_tree():
		return null
	return target if target.editable else null


func _insert(text: String) -> void:
	var field := _editable_target()
	if field is LineEdit:
		var line := field as LineEdit
		if line.has_selection():
			line.delete_text(line.get_selection_from_column(), line.get_selection_to_column())
		line.insert_text_at_caret(text)
		# The LineEdit API does not emit it, unlike typing.
		line.text_changed.emit(line.text)
	elif field is TextEdit:
		var edit := field as TextEdit
		if edit.has_selection():
			edit.delete_selection()
		edit.insert_text_at_caret(text)


func _backspace() -> void:
	var field := _editable_target()
	if field is LineEdit:
		var line := field as LineEdit
		if line.has_selection():
			line.delete_text(line.get_selection_from_column(), line.get_selection_to_column())
		elif line.caret_column > 0:
			line.delete_text(line.caret_column - 1, line.caret_column)
		else:
			return
		line.text_changed.emit(line.text)
	elif field is TextEdit:
		(field as TextEdit).backspace()


func _enter() -> void:
	var field := _editable_target()
	if field is TextEdit and not enter_submits_text_edit:
		_insert("\n")
		return
	var text: String = target.text if is_instance_valid(target) else ""
	if field is LineEdit:
		(field as LineEdit).text_submitted.emit(text)
	_text_on_target = text
	text_submitted.emit(text)


func _cancel() -> void:
	var field := _editable_target()
	if field and restore_on_cancel:
		if field is LineEdit:
			(field as LineEdit).text = _text_on_target
			(field as LineEdit).caret_column = _text_on_target.length()
		else:
			(field as TextEdit).text = _text_on_target
	_shift = false
	_update_labels()
	cancelled.emit()


func _watch(viewport: Viewport) -> void:
	if _watched.has(viewport):
		return
	_watched.push_back(viewport)
	viewport.gui_focus_changed.connect(_on_focus_changed)


func _on_node_added(node: Node) -> void:
	if node is Viewport:
		_watch(node)


func _on_focus_changed(control: Control) -> void:
	if not auto_target or control == null:
		return
	if control is LineEdit or control is TextEdit:
		if control != target:
			set_target(control)
	elif is_instance_valid(target) and control.get_viewport() == target.get_viewport() \
			and not is_ancestor_of(control):
		# Something else took the focus in the target's panel.
		set_target(null)
