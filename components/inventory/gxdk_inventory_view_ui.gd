#-------------------------------------------------------------------------------
# gxdk_inventory_view_ui.gd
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
class_name GXDKInventoryViewUI
extends PanelContainer

## The 2D interface inside the [GXDKInventoryView]'s viewport: section tabs and a grid of tiles.
##
## The scene [code]gxdk_inventory_view_ui.tscn[/code]: a [PanelContainer] (background
## [member GXDKInventoryViewStyle.panel]) with a [code]Header[/code] [PanelContainer]
## ([member GXDKInventoryViewStyle.header]) holding the [code]Tabs[/code] row and a
## [code]Body[/code] [PanelContainer] ([member GXDKInventoryViewStyle.grid]) holding the
## [code]Grid[/code]. Tabs and tiles are instanced from [member tab_scene] and [member tile_scene]
## and reused (none is created per frame).

## Emitted when a tile is pressed with the fingertip or the laser.
signal tile_pressed(section: StringName, index: int)
## Emitted when the section shown changes.
signal section_selected(section: StringName)

## The look of the view.
@export var style: GXDKInventoryViewStyle:
	set(value):
		style = value
		if is_inside_tree():
			apply_style()

## Scene of a tab (root [GXDKInventoryTab]).
@export var tab_scene: PackedScene

## Scene of a tile (root [GXDKInventoryTile]).
@export var tile_scene: PackedScene

var _inventory: GXDKInventory
var _ids: Array[StringName] = []
var _selected: StringName = &""
var _tabs: Array[GXDKInventoryTab] = []
var _tiles: Array[GXDKInventoryTile] = []
var _hover_tile: GXDKInventoryTile
# The grid's own column count, put back while the editor saves.
var _scene_columns: int = -1

@onready var _header: PanelContainer = $VBox/Header
@onready var _tab_row: HBoxContainer = $VBox/Header/Tabs
@onready var _body: PanelContainer = $VBox/Body
@onready var _grid: GridContainer = $VBox/Body/Grid


func _ready() -> void:
	_scene_columns = _grid.columns
	apply_style()


# The style is applied in the editor too, but it belongs to the style resource: the scene (and the
# scenes that instance this one) must not save copies of its boxes, gaps or columns.
func _notification(what: int) -> void:
	if not is_node_ready():
		return
	if what == NOTIFICATION_EDITOR_PRE_SAVE:
		for control: Control in [self, _header, _body]:
			control.remove_theme_stylebox_override(&"panel")
		_grid.remove_theme_constant_override(&"h_separation")
		_grid.remove_theme_constant_override(&"v_separation")
		_grid.columns = _scene_columns
	elif what == NOTIFICATION_EDITOR_POST_SAVE:
		apply_style()


## Applies [member style] to the panel, the header, the grid area and every tab and tile.
func apply_style() -> void:
	if not style or not is_node_ready():
		return
	_set_panel(self, style.panel)
	_set_panel(_header, style.header)
	_set_panel(_body, style.grid)
	_grid.columns = style.columns
	_grid.add_theme_constant_override(&"h_separation", style.tile_gap)
	_grid.add_theme_constant_override(&"v_separation", style.tile_gap)
	if _inventory:
		refresh()


## Shows the sections [param ids] of [param inventory] (the first one with items selected).
func show_sections(inventory: GXDKInventory, ids: Array[StringName]) -> void:
	_inventory = inventory
	_ids = ids.duplicate()
	_selected = &""
	for id in _ids:
		if inventory.get_used(id) > 0:
			_selected = id
			break
	if _selected == &"" and not _ids.is_empty():
		_selected = _ids[0]
	refresh()


## The section shown.
func get_selected() -> StringName:
	return _selected


## Shows section [param id].
func select(id: StringName) -> void:
	if id == _selected or not _ids.has(id):
		return
	_selected = id
	refresh()
	section_selected.emit(id)


## Redraws the tabs and the tiles from the inventory.
func refresh() -> void:
	if not _inventory or not style or not is_node_ready():
		return
	# Tabs: one per section, reused.
	while _tabs.size() < _ids.size() and tab_scene:
		var tab := tab_scene.instantiate() as GXDKInventoryTab
		_tab_row.add_child(tab)
		tab.pressed.connect(_on_tab_pressed.bind(tab))
		_tabs.push_back(tab)
	for i in _tabs.size():
		var tab := _tabs[i]
		tab.visible = i < _ids.size()
		if tab.visible:
			var section := _inventory.get_section(_ids[i])
			tab.set_section(section, _inventory.get_used(section.id), style)
			tab.set_selected(section.id == _selected)
	# Tiles: the capacity of the section shown.
	var section := _inventory.get_section(_selected)
	var capacity := section.capacity if section else 0
	while _tiles.size() < capacity and tile_scene:
		var tile := tile_scene.instantiate() as GXDKInventoryTile
		_grid.add_child(tile)
		tile.pressed.connect(_on_tile_pressed.bind(tile))
		_tiles.push_back(tile)
	var entries: Array[Dictionary] = []
	if section:
		entries = _inventory.get_entries(_selected)
	var tile_px := _tile_size(capacity)
	for i in _tiles.size():
		var tile := _tiles[i]
		tile.visible = i < capacity
		if not tile.visible:
			continue
		tile.custom_minimum_size = tile_px
		tile.section = _selected
		tile.index = i if i < entries.size() else -1
		tile.set_entry(entries[i] if i < entries.size() else {}, style)


## Flashes the tab of [param id] (and its free tiles if shown) as rejected.
func flash(id: StringName) -> void:
	var tab := _tab_of(id)
	if tab:
		tab.set_rejected(true)
	var shown := id == _selected
	if shown:
		for tile in _tiles:
			if tile.visible:
				tile.set_rejected(true)
	if not is_inside_tree() or not style:
		return
	await get_tree().create_timer(style.reject_flash_time).timeout
	if is_instance_valid(tab):
		tab.set_rejected(false)
	if shown:
		for tile in _tiles:
			tile.set_rejected(false)


## The tiles with an item, shown now.
func get_item_tiles() -> Array[GXDKInventoryTile]:
	var out: Array[GXDKInventoryTile] = []
	for tile in _tiles:
		if tile.visible and tile.index >= 0:
			out.push_back(tile)
	return out


## Marks [param tile] as the one the other hand would take (null: none).
func set_hover_tile(tile: GXDKInventoryTile) -> void:
	if tile == _hover_tile:
		return
	if is_instance_valid(_hover_tile):
		_hover_tile.set_hovered_by_hand(false)
	_hover_tile = tile
	if tile:
		tile.set_hovered_by_hand(true)


func _tile_size(capacity: int) -> Vector2:
	var columns := maxi(style.columns, 1)
	var rows := maxi(ceili(float(capacity) / columns), 1)
	# From the viewport, not from the containers: on the first refresh they are not laid out yet.
	var area := get_viewport_rect().size - _margins(self) - _margins(_body)
	area.y -= _header.get_combined_minimum_size().y + 8.0
	var w := (area.x - style.tile_gap * (columns - 1)) / columns
	var h := (area.y - style.tile_gap * (rows - 1)) / rows
	var side := minf(minf(w, h), minf(style.tile_size.x, style.tile_size.y))
	return Vector2.ONE * maxf(side, 16.0)


func _margins(control: PanelContainer) -> Vector2:
	var box := control.get_theme_stylebox(&"panel")
	return box.get_minimum_size() if box else Vector2.ZERO


func _tab_of(id: StringName) -> GXDKInventoryTab:
	for tab in _tabs:
		if tab.visible and tab.section == id:
			return tab
	return null


func _on_tab_pressed(tab: GXDKInventoryTab) -> void:
	select(tab.section)


func _on_tile_pressed(tile: GXDKInventoryTile) -> void:
	if tile.index >= 0:
		tile_pressed.emit(tile.section, tile.index)


static func _set_panel(control: Control, box: StyleBox) -> void:
	if box:
		control.add_theme_stylebox_override(&"panel", box)
	else:
		control.remove_theme_stylebox_override(&"panel")
