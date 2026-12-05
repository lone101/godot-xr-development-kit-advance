#-------------------------------------------------------------------------------
# gxdk_inventory_tile.gd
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
class_name GXDKInventoryTile
extends Button

## One tile of the [GXDKInventoryView]: an item's icon and, for a stack, how many copies.
##
## The scene [code]gxdk_inventory_tile.tscn[/code] (instanced by [GXDKInventoryViewUI] for each
## tile of the section shown) can be replaced by the game's own: keep a [TextureRect] named
## [code]Icon[/code] and a [Label] named [code]Count[/code] inside a [PanelContainer] named
## [code]Badge[/code].

## Section of the tile.
var section: StringName = &""
## Index of the tile in its section (-1 for a free tile).
var index: int = -1

var _style: GXDKInventoryViewStyle
var _hovered_by_hand: bool = false
var _rejected: bool = false

@onready var _icon: TextureRect = get_node_or_null(^"Icon")
@onready var _badge: Control = get_node_or_null(^"Badge")
@onready var _count: Label = get_node_or_null(^"Badge/Count")


## Shows [param entry] ([code]{item, count}[/code], empty for a free tile).
func set_entry(entry: Dictionary, style: GXDKInventoryViewStyle) -> void:
	_style = style
	var item: GXDKItemDefinition = entry.get("item")
	disabled = item == null
	tooltip_text = item.display_name if item else ""
	if _icon:
		_icon.texture = item.icon if item else null
	var n: int = entry.get("count", 0)
	if _badge:
		_badge.visible = n > 1
	if _count:
		_count.text = str(n)
	_apply()


## Marks the tile as the one the other hand would take.
func set_hovered_by_hand(value: bool) -> void:
	if value != _hovered_by_hand:
		_hovered_by_hand = value
		_apply()


## Flashes the tile as rejected (true) or back to normal.
func set_rejected(value: bool) -> void:
	_rejected = value
	_apply()


func _apply() -> void:
	if not _style:
		return
	var normal := _style.tile_empty if disabled else _style.tile_normal
	if _rejected and _style.tile_rejected:
		normal = _style.tile_rejected
	elif _hovered_by_hand and _style.tile_hover:
		normal = _style.tile_hover
	_set_box(&"normal", normal)
	_set_box(&"disabled", _style.tile_rejected if _rejected and _style.tile_rejected \
		else _style.tile_empty)
	_set_box(&"hover", _style.tile_hover if not _rejected else normal)
	_set_box(&"pressed", _style.tile_pressed)
	if _badge:
		_set_panel(_badge, _style.count_badge)
	if _count:
		_count.add_theme_font_size_override(&"font_size", _style.count_font_size)
		_count.add_theme_color_override(&"font_color", _style.count_color)
		if _style.font:
			_count.add_theme_font_override(&"font", _style.font)


func _set_box(slot: StringName, box: StyleBox) -> void:
	if box:
		add_theme_stylebox_override(slot, box)
	else:
		remove_theme_stylebox_override(slot)


static func _set_panel(control: Control, box: StyleBox) -> void:
	if box:
		control.add_theme_stylebox_override(&"panel", box)
	else:
		control.remove_theme_stylebox_override(&"panel")
