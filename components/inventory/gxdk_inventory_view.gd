#-------------------------------------------------------------------------------
# gxdk_inventory_view.gd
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
class_name GXDKInventoryView
extends Node3D

## The inventory seen in VR: a 2D panel with the sections of a body slot, opened by a
## [GXDKBodyInventory].
##
## The scene [code]gxdk_inventory_view.tscn[/code]: a [GXDKFrameLimitedSubViewport] with the
## [GXDKInventoryViewUI] inside, shown by a [GXDKUI2Din3D] with an opaque, unshaded material of
## the scene (one draw call; nothing is created at run time). The fingertip
## ([GXDKFingertipTouch]) and the laser ([GXDKPointer]) press tabs and tiles like any panel; the
## other hand takes a tile by gripping in front of it ([method get_tile_near]).[br][br]
## While closed it is hidden and its process is off (also the viewport's), so it costs nothing.
## Its look is a [GXDKInventoryViewStyle] ([member style]): the background of the panel, the tab
## bar, the tile area, each tab, counter, tile and count badge.[br][br]
## [GXDKInventoryView3D] is the alternative with 3D tiles and the same interface: a
## [GXDKBodyInventory] uses whichever its [member GXDKBodyInventory.view] points at.

## Emitted when a tile is pressed with the fingertip or the laser ([param hand] is null: the
## item goes to the hand that opened the view).
signal chosen(section: StringName, index: int, hand: GXDKCollisionHand)

## Where the panel goes while open.
enum Anchor {
	HAND, ## Above the hand that opened it, facing the head; it follows the hand.
	CHEST, ## In front of the chest where it opened; it stays there (moving with the player).
}

## Where the panel goes while open.
@export var anchor: Anchor = Anchor.HAND

## With [constant HAND]: offset from the hand, in the head's frame (X right, Y up, -Z forward).
@export var hand_offset: Vector3 = Vector3(0.0, 0.16, 0.0)

## With [constant CHEST]: distance in front of the head and drop below it (m).
@export var chest_offset: Vector2 = Vector2(0.38, 0.3)

## The look of the view (passed to the [GXDKInventoryViewUI]).
@export var style: GXDKInventoryViewStyle:
	set(value):
		style = value
		if ui:
			ui.style = value

## The 2D interface.
@export var ui: GXDKInventoryViewUI

## The panel that shows it.
@export var panel: GXDKUI2Din3D

## The viewport the interface is drawn in.
@export var viewport: SubViewport

var _open: bool = false
var _body: GXDKBodyInventory
var _hand: GXDKCollisionHand
var _camera: XRCamera3D


func _ready() -> void:
	if ui and style:
		ui.style = style
	if Engine.is_editor_hint():
		return
	if ui:
		ui.tile_pressed.connect(_on_tile_pressed)
	_set_open(false)


## True while open.
func is_open() -> bool:
	return _open


## Opens the view with the sections [param ids] of [param body]'s inventory, for [param hand].
func open(body: GXDKBodyInventory, ids: Array[StringName], hand: GXDKCollisionHand) -> void:
	_body = body
	_hand = hand
	_camera = null
	var origin := GXDK.get_xr_origin(body)
	if origin:
		for child in origin.get_children():
			if child is XRCamera3D:
				_camera = child
				break
	var inventory := body.get_inventory()
	if inventory and not inventory.changed.is_connected(_on_changed):
		inventory.changed.connect(_on_changed)
	_set_open(true)
	if ui:
		ui.show_sections(inventory, ids)
	_place(true)


## Closes the view.
func close() -> void:
	if _body and _body.get_inventory() \
			and _body.get_inventory().changed.is_connected(_on_changed):
		_body.get_inventory().changed.disconnect(_on_changed)
	if ui:
		ui.set_hover_tile(null)
	_set_open(false)
	_hand = null


## Flashes section [param id] as rejected (its tab, and its tiles if shown).
func flash_section(id: StringName) -> void:
	if ui and _open:
		ui.flash(id)


## The tile with an item whose centre is within [param reach] of [param point] (in the world), as
## [code]{section, index, tile}[/code], or an empty dictionary.
func get_tile_near(point: Vector3, reach: float) -> Dictionary:
	if not _open or not ui or not panel:
		return {}
	var best := {}
	var best_d := reach
	for tile in ui.get_item_tiles():
		var d := get_tile_position(tile).distance_to(point)
		if d <= best_d:
			best_d = d
			best = {section = tile.section, index = tile.index, tile = tile}
	return best


## The tiles with an item shown now ([GXDKInventoryTile]s here; the 3D view's own tiles in
## [GXDKInventoryView3D]): what [method get_tile_position] takes.
func get_tiles() -> Array[Node]:
	var out: Array[Node] = []
	if ui and _open:
		out.assign(ui.get_item_tiles())
	return out


## Centre of [param tile] (one of [method get_tiles]) in the world.
func get_tile_position(tile: Node) -> Vector3:
	var control := tile as Control
	if not control or not panel:
		return global_position
	var vp := Vector2(viewport.size) if viewport else Vector2.ONE
	var c := control.get_global_rect().get_center() / vp
	var local := Vector3((c.x - 0.5) * panel.display_size.x, (0.5 - c.y) * panel.display_size.y,
		0.0)
	return panel.global_transform * local


func _process(_delta: float) -> void:
	if Engine.is_editor_hint() or not _open:
		return
	if anchor == Anchor.HAND:
		_place(false)
	_update_hover()


func _place(first: bool) -> void:
	if not _camera or not is_instance_valid(_hand):
		return
	var head := _camera.global_transform
	# The player's up (the XROrigin3D's), not the world's: a player rolled or upside down
	# (zero g) gets the panel straight.
	var up := _player_up()
	var flat := -head.basis.z
	flat -= up * up.dot(flat)
	if flat.length_squared() < 1e-6:
		flat = Vector3.FORWARD - up * up.dot(Vector3.FORWARD)
		if flat.length_squared() < 1e-6:
			# Facing along the player's up: the crown is used.
			flat = head.basis.y if up.dot(-head.basis.z) < 0.0 else -head.basis.y
	var frame := Basis.looking_at(flat.normalized(), up)
	var pos: Vector3
	if anchor == Anchor.HAND:
		pos = _hand.global_position + frame * hand_offset
	elif first:
		pos = head.origin + flat.normalized() * chest_offset.x - up * chest_offset.y
	else:
		return
	# The panel's front (+Z) faces the head.
	var away := pos - head.origin
	if away.length_squared() < 1e-6 or absf(away.normalized().dot(up)) > 0.98:
		return
	global_transform = Transform3D(Basis.looking_at(away.normalized(), up), pos)


# The player's up in the world: the XROrigin3D's, which turns with a body on a wall or rolled.
func _player_up() -> Vector3:
	var origin := _camera.get_parent() as Node3D if _camera else null
	var up := origin.global_basis.y if origin else Vector3.UP
	return up.normalized() if up.length_squared() > 1e-6 else Vector3.UP


# Lights the tile the other hand would take.
func _update_hover() -> void:
	if not ui:
		return
	var hover: GXDKInventoryTile = null
	for h in GXDKInventoryHand.get_all():
		if h.get_hand() != _hand and h.get_state() == GXDKInventoryHand.State.CHOOSE:
			var t := get_tile_near(h.get_grab_point(), h.tile_reach)
			if not t.is_empty():
				hover = t.tile
	ui.set_hover_tile(hover)


func _set_open(value: bool) -> void:
	_open = value
	visible = value
	process_mode = Node.PROCESS_MODE_INHERIT if value else Node.PROCESS_MODE_DISABLED
	if viewport:
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if value \
			else SubViewport.UPDATE_DISABLED


func _on_changed() -> void:
	if ui and _open:
		ui.refresh()


func _on_tile_pressed(section: StringName, index: int) -> void:
	chosen.emit(section, index, null)
