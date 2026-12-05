#-------------------------------------------------------------------------------
# gxdk_inventory_tab.gd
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
class_name GXDKInventoryTab
extends Button

## One section tab of the [GXDKInventoryView]: icon, name and the "n / max" counter.
##
## The scene [code]gxdk_inventory_tab.tscn[/code] (instanced by [GXDKInventoryViewUI] for each
## section) can be replaced by the game's own: keep a [TextureRect] named [code]Icon[/code], a
## [Label] named [code]Title[/code] and a [Label] named [code]Count[/code] inside a
## [PanelContainer] named [code]Counter[/code] (all under an [HBoxContainer] named
## [code]Row[/code]).

## Section of the tab.
var section: StringName = &""

var _style: GXDKInventoryViewStyle
var _selected: bool = false
var _full: bool = false
var _rejected: bool = false

@onready var _icon: TextureRect = get_node_or_null(^"Row/Icon")
@onready var _title: Label = get_node_or_null(^"Row/Title")
@onready var _counter: Control = get_node_or_null(^"Row/Counter")
@onready var _count: Label = get_node_or_null(^"Row/Counter/Count")


## Shows [param data] for its section: the section resource, tiles used and capacity.
func set_section(data: GXDKInventorySection, used: int, style: GXDKInventoryViewStyle) -> void:
	_style = style
	section = data.id
	_full = used >= data.capacity
	if _icon:
		_icon.texture = data.icon
		_icon.visible = data.icon != null
		_icon.custom_minimum_size = Vector2.ONE * style.tab_icon_size
	if _title:
		_title.text = data.display_name if data.display_name != "" else String(data.id)
	if _count:
		_count.text = "%d / %d" % [used, data.capacity]
	_apply()


## Marks the tab as the one shown.
func set_selected(value: bool) -> void:
	_selected = value
	_apply()


## Flashes the tab as rejected (true) or back to normal.
func set_rejected(value: bool) -> void:
	_rejected = value
	_apply()


func _apply() -> void:
	if not _style:
		return
	var box := _style.tab_normal
	if _rejected and _style.tab_rejected:
		box = _style.tab_rejected
	elif _selected and _style.tab_selected:
		box = _style.tab_selected
	elif _full and _style.tab_full:
		box = _style.tab_full
	for slot: StringName in [&"normal", &"pressed", &"disabled"]:
		_set_box(slot, box)
	_set_box(&"hover", box if _rejected or _selected or not _style.tab_hover else _style.tab_hover)
	if _counter:
		if _style.counter:
			_counter.add_theme_stylebox_override(&"panel", _style.counter)
		else:
			_counter.remove_theme_stylebox_override(&"panel")
	for label: Label in [_title, _count]:
		if not label:
			continue
		label.add_theme_font_size_override(&"font_size", _style.font_size)
		if _style.font:
			label.add_theme_font_override(&"font", _style.font)
	if _title:
		_title.add_theme_color_override(&"font_color", _style.font_color)
	if _count:
		_count.add_theme_color_override(&"font_color",
			_style.full_color if _full else _style.counter_color)


func _set_box(slot: StringName, box: StyleBox) -> void:
	if box:
		add_theme_stylebox_override(slot, box)
	else:
		remove_theme_stylebox_override(slot)
