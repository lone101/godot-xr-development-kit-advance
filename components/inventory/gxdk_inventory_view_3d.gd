#-------------------------------------------------------------------------------
# gxdk_inventory_view_3d.gd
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
class_name GXDKInventoryView3D
extends GXDKInventoryView

## The inventory seen in VR as 3D tiles: the alternative to the 2D panel of [GXDKInventoryView],
## with the same interface ([method open], [method close], [method get_tile_near],
## [method get_tile_position], [method flash_section] and the [signal chosen] signal).
##
## The scene [code]gxdk_inventory_view_3d.tscn[/code]. A [GXDKBodyInventory] uses it when its
## [member GXDKBodyInventory.view] points at one; the 2D view stays the default. All the sections
## of the slot are shown at once, as rings around the view's centre (the hand that opened it, with
## [constant GXDKInventoryView.HAND]) or as rows ([member layout]), each with its name and its
## "n / max" counter, and in each tile the item as a small model, turning while a hand is on it.
## [br][br]
## [b]For the Quest.[/b] Nothing is created at run time but nodes: the tiles, the count badges and
## the plates behind the names are instances of one [MultiMesh] of the scene, with an unshaded,
## opaque material that takes each one's colour (one draw call for all of them). A miniature
## reuses the meshes and materials of the item ([member GXDKItemDefinition.miniature_mesh], or
## those of its scene, read once per definition): it costs the draw calls of those meshes. The
## names and the counters are [Label3D]s with an alpha cut (no blending), one draw call each.
## [br][br]
## [b]Hands.[/b] The other hand takes a tile by gripping in front of it ([method get_tile_near],
## through [GXDKInventoryHand]), as in the 2D view. The fingertip ([GXDKFingertipTouch]) and the
## laser ([GXDKPointer]) press a tile on the flat area in front of the tiles' faces (an [Area3D]
## that looks like a panel to them): pressed and released on the same tile, its item goes to the
## hand that opened the view. Closed, the view is hidden, its processing is off and its area does
## not collide.


## How the tiles are laid out.
enum Layout {
	## Each section is a ring around the view's centre, the first one the innermost, with its name
	## at the top.
	RINGS,
	## Each section is a row (or several, past [member columns]), one under the other, with its
	## name above.
	ROWS,
}

const _TILT := Vector3(-0.45, 0.6, 0.0)   # how a miniature is turned (radians, XYZ)
const _AREA_DEPTH := 0.01

# Per definition: [parts, aabb] of its miniature, parts = [[mesh, transform, surface materials,
# material override], ...]. Read once.
static var _miniatures: Dictionary = {}

## How the tiles are laid out.
@export var layout: Layout = Layout.RINGS:
	set(value):
		layout = value
		_relayout()

@export_group("Tiles")
## Side of a tile (m).
@export_range(0.02, 0.15, 0.001, "suffix:m") var tile_size: float = 0.05:
	set(value):
		tile_size = value
		_relayout()
## Space between two tiles (m).
@export_range(0.0, 0.05, 0.001, "suffix:m") var tile_gap: float = 0.012:
	set(value):
		tile_gap = value
		_relayout()
## Thickness of a tile, behind the plane its face is on (m).
@export_range(0.002, 0.05, 0.001, "suffix:m") var tile_depth: float = 0.01:
	set(value):
		tile_depth = value
		_relayout()
## The most tiles a section shows (its capacity, or fewer).
@export_range(1, 48, 1) var max_tiles: int = 12:
	set(value):
		max_tiles = value
		_relayout()
## Show the free tiles of each section up to its capacity.
@export var show_empty: bool = true:
	set(value):
		show_empty = value
		_relayout()
## Fraction of a tile the miniature fills.
@export_range(0.3, 1.0, 0.05) var miniature_fill: float = 0.75:
	set(value):
		miniature_fill = value
		_relayout()
## How fast the miniature of the tile a hand is on turns (degrees per second; 0 = still).
@export_range(0.0, 360.0, 1.0, "suffix:°/s") var hover_spin: float = 90.0

@export_group("Rings")
## Radius of the first section's ring (m); a ring grows if its tiles do not fit.
@export_range(0.03, 0.5, 0.005, "suffix:m") var ring_radius: float = 0.1:
	set(value):
		ring_radius = value
		_relayout()
## Least distance between two rings (m).
@export_range(0.03, 0.3, 0.005, "suffix:m") var ring_spacing: float = 0.07:
	set(value):
		ring_spacing = value
		_relayout()

@export_group("Rows")
## Tiles per row; a section with more takes several rows.
@export_range(1, 24, 1) var columns: int = 6:
	set(value):
		columns = value
		_relayout()

@export_group("Colours")
## A tile with an item.
@export var tile_color: Color = Color(0.17, 0.2, 0.26)
## A free tile.
@export var empty_color: Color = Color(0.08, 0.09, 0.11)
## The tile a hand, the fingertip or the laser is on.
@export var hover_color: Color = Color(0.22, 0.5, 0.85)
## The tiles of a full section (its name takes the style's
## [member GXDKInventoryViewStyle.full_color]).
@export var full_tile_color: Color = Color(0.42, 0.27, 0.14)
## The tiles of a section that just rejected an item ([method flash_section]).
@export var rejected_color: Color = Color(0.75, 0.16, 0.12)
## The badge behind a counter and the plate behind a section's name.
@export var plate_color: Color = Color(0.05, 0.055, 0.07)
## Size of a text pixel of the names and counters (m); the font sizes are the style's.
@export_range(0.0002, 0.005, 0.0001, "suffix:m") var label_pixel_size: float = 0.0006:
	set(value):
		label_pixel_size = value
		_relayout()

@export_group("Parts")
## The instances of the tiles, badges and plates (a [MultiMesh] with colours, local to the scene).
@export var tiles: MultiMeshInstance3D
## The flat area the fingertip and the laser press ([code]gxdk_inventory_view_3d_area.gd[/code]).
@export var area: Area3D
## The area's box.
@export var area_shape: CollisionShape3D
## Parent of the tiles' nodes, the names and the area (moved to centre the rows).
@export var content: Node3D


var _ids: Array[StringName] = []
var _pool: Array[Tile] = []
var _shown: int = 0
var _labels: Array[Label3D] = []
var _label_plates: Array[int] = []      # per label shown, its plate's instance
var _label_sections: Array[StringName] = []
var _transforms: Array[Transform3D] = []
var _colors: Array[Color] = []
var _hand_hover: Tile
var _pointer_hover: Dictionary = {}     # GXDKPointer -> Tile (or null)
var _pointer_pressed: Dictionary = {}   # GXDKPointer -> Tile (or null)
var _flash: Dictionary = {}             # section -> seconds left


## One tile of the 3D view: what [method get_tile_near] gives as [code]tile[/code] and
## [method get_tile_position] takes. Its origin is the centre of its face.
class Tile extends Node3D:
	## Section of the tile.
	var section: StringName = &""
	## Index of the tile in its section (-1 for a free tile).
	var index: int = -1
	## The item it shows (null for a free tile).
	var item: GXDKItemDefinition
	## Copies in the tile.
	var count: int = 0
	## True if its section is full.
	var full: bool = false
	var instance: int = -1          # the tile's instance in the MultiMesh
	var badge: int = -1             # the counter badge's instance, or -1
	var holder: Node3D              # the miniature, turned and scaled
	var meshes: Array[MeshInstance3D] = []
	var shown_item: GXDKItemDefinition
	var counter: Label3D
	var spin: float = 0.0


func _ready() -> void:
	if area and area.has_method(&"set_view"):
		area.call(&"set_view", self)
	super()


## Opens the view with the sections [param ids] of [param body]'s inventory, for [param hand].
func open(body: GXDKBodyInventory, ids: Array[StringName], hand: GXDKCollisionHand) -> void:
	_ids = ids.duplicate()
	_flash.clear()
	super(body, ids, hand)
	_rebuild()


## Closes the view.
func close() -> void:
	super()
	_hand_hover = null
	_pointer_hover.clear()
	_pointer_pressed.clear()
	_flash.clear()


## Flashes section [param id] as rejected: its name and its tiles, for the style's
## [member GXDKInventoryViewStyle.reject_flash_time].
func flash_section(id: StringName) -> void:
	if not _open or not _ids.has(id):
		return
	_flash[id] = style.reject_flash_time if style else 0.6
	_refresh_colors()


## The tile with an item whose centre is within [param reach] of [param point] (in the world), as
## [code]{section, index, tile}[/code] (a [GXDKInventoryView3D.Tile]), or an empty dictionary.
func get_tile_near(point: Vector3, reach: float) -> Dictionary:
	if not _open:
		return {}
	var best := {}
	var best_d := reach
	for i in _shown:
		var tile := _pool[i]
		if tile.index < 0:
			continue
		var d := tile.global_position.distance_to(point)
		if d <= best_d:
			best_d = d
			best = {section = tile.section, index = tile.index, tile = tile}
	return best


## The tiles with an item shown now ([GXDKInventoryView3D.Tile]s).
func get_tiles() -> Array[Node]:
	var out: Array[Node] = []
	if _open:
		for i in _shown:
			if _pool[i].index >= 0:
				out.push_back(_pool[i])
	return out


## Every tile shown now, free ones included, in order: the sections, then each one's tiles.
func get_all_tiles() -> Array[Node]:
	var out: Array[Node] = []
	if _open:
		for i in _shown:
			out.push_back(_pool[i])
	return out


## Centre of the face of [param tile] (one of [method get_tiles]) in the world.
func get_tile_position(tile: Node) -> Vector3:
	var t := tile as Node3D
	return t.global_position if t else global_position


## The colour [param tile] is drawn with now (with the hovers and the flashes), as given to the
## [MultiMesh].
func get_tile_color(tile: Node) -> Color:
	var t := tile as Tile
	return _colors[t.instance] if t and t.instance >= 0 and t.instance < _colors.size() \
		else Color.BLACK


## The tile under [param point] (in the world, projected on the tiles' plane), free ones
## included, or null.
func get_tile_at(point: Vector3) -> Node3D:
	if not _open:
		return null
	var local := _content().global_transform.affine_inverse() * point
	var half := (tile_size + tile_gap) * 0.5
	for i in _shown:
		var p := _pool[i].position
		if absf(local.x - p.x) <= half and absf(local.y - p.y) <= half:
			return _pool[i]
	return null


func _process(delta: float) -> void:
	super(delta)
	if Engine.is_editor_hint() or not _open:
		return
	if not _flash.is_empty():
		for id: StringName in _flash.keys():
			_flash[id] -= delta
			if _flash[id] <= 0.0:
				_flash.erase(id)
		if _flash.is_empty():
			_refresh_colors()
	if hover_spin > 0.0:
		for i in _shown:
			var tile := _pool[i]
			if tile.holder and tile.holder.visible and _is_hovered(tile):
				tile.spin = wrapf(tile.spin + deg_to_rad(hover_spin) * delta, 0.0, TAU)
				_pose_miniature(tile)


# Lights the tile the other hand would take.
func _update_hover() -> void:
	var hover: Tile = null
	for h in GXDKInventoryHand.get_all():
		if h.get_hand() != _hand and h.get_state() == GXDKInventoryHand.State.CHOOSE:
			var t := get_tile_near(h.get_grab_point(), h.tile_reach)
			if not t.is_empty():
				hover = t.tile
	if hover != _hand_hover:
		_hand_hover = hover
		_refresh_colors()


func _set_open(value: bool) -> void:
	super(value)
	if area_shape:
		area_shape.disabled = not value


func _on_changed() -> void:
	if _open:
		_rebuild()


## What the area gets from the fingertip and the laser (see gxdk_inventory_view_3d_area.gd).
func _on_pointer_event(event: GXDKPointer.PointerEvent) -> void:
	if not _open:
		return
	var pointer := event.pointer
	if event is GXDKPointer.LostFocusEvent:
		_pointer_hover.erase(pointer)
		_pointer_pressed.erase(pointer)
		_refresh_colors()
		return
	var tile := get_tile_at(event.pointing_at) as Tile
	_pointer_hover[pointer] = tile
	if event is GXDKPointer.PressedEvent:
		_pointer_pressed[pointer] = tile
	elif event is GXDKPointer.ReleasedEvent:
		var was: Tile = _pointer_pressed.get(pointer)
		_pointer_pressed.erase(pointer)
		if was and was == tile and tile.index >= 0:
			chosen.emit(tile.section, tile.index, null)
			return
	_refresh_colors()


# Lays the sections out again from the inventory.
func _rebuild() -> void:
	var inventory := _body.get_inventory() if _body and is_instance_valid(_body) else null
	if not inventory or not tiles or not tiles.multimesh:
		return
	_shown = 0
	_transforms.clear()
	_colors.clear()
	_label_plates.clear()
	_label_sections.clear()
	var label_count := 0
	var ring_r := 0.0
	var row_y := 0.0
	var font_px := style.font_size if style else 24
	var count_px := style.count_font_size if style else 22
	var pitch := tile_size + tile_gap
	for id in _ids:
		var section := inventory.get_section(id)
		if not section:
			continue
		var entries := inventory.get_entries(id)
		var n := mini(maxi(section.capacity if show_empty else 0, entries.size()), max_tiles)
		var full := inventory.is_full(id)
		var title := "%s  %d / %d" % [section.display_name if section.display_name != "" \
			else String(id), entries.size(), section.capacity]
		var label := _label(label_count, font_px)
		label_count += 1
		label.text = title
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if layout == Layout.RINGS \
			else HORIZONTAL_ALIGNMENT_LEFT
		var title_w := _text_width(title, font_px)
		var title_h := font_px * label_pixel_size
		# Where each tile and the name go.
		var points: Array[Vector3] = []
		var title_at: Vector3
		if layout == Layout.RINGS:
			var needed := (n * pitch + title_w + 2.0 * tile_gap) / TAU
			ring_r = maxf(maxf(ring_radius, needed), ring_r + ring_spacing) if label_count > 1 \
				else maxf(ring_radius, needed)
			title_at = Vector3(0.0, ring_r, 0.0)
			# The name takes the top of the ring; the tiles go round clockwise from it.
			var gap := (title_w * 0.5 + tile_size * 0.5 + tile_gap) / ring_r
			var span := TAU - 2.0 * gap
			for i in n:
				var a := PI * 0.5 - gap - (span * (i + 0.5) / maxf(n, 1))
				points.append(Vector3(cos(a), sin(a), 0.0) * ring_r)
		else:
			var cols := maxi(columns, 1)
			title_at = Vector3(-tile_size * 0.5, row_y - title_h * 0.5, 0.0)
			row_y -= title_h + tile_gap
			for i in n:
				points.append(Vector3((i % cols) * pitch, row_y - tile_size * 0.5
					- floori(float(i) / cols) * pitch, 0.0))
			row_y -= ceili(float(n) / cols) * pitch + tile_gap
		label.position = title_at + Vector3(0.0, 0.0, 0.003)
		label.modulate = (style.full_color if style else Color(1.0, 0.62, 0.35)) if full \
			else (style.font_color if style else Color.WHITE)
		var plate_w := title_w + tile_gap
		var plate_at := title_at + Vector3(title_w * 0.5 if layout == Layout.ROWS else 0.0, 0.0,
			0.0)
		_label_plates.append(_add_instance(Transform3D(Basis.from_scale(Vector3(plate_w,
			title_h * 1.5, 0.002)), plate_at), plate_color))
		_label_sections.append(id)
		for i in n:
			var tile := _tile(_shown)
			_shown += 1
			tile.section = id
			tile.index = i if i < entries.size() else -1
			tile.item = entries[i].item if i < entries.size() else null
			tile.count = entries[i].count if i < entries.size() else 0
			tile.full = full
			tile.visible = true
			tile.position = points[i]
			tile.instance = _add_instance(Transform3D(Basis.from_scale(Vector3(tile_size,
				tile_size, tile_depth)), points[i] - Vector3(0.0, 0.0, tile_depth * 0.5)), tile_color)
			tile.badge = -1
			_set_miniature(tile)
			var show_count := tile.count > 1
			tile.counter.visible = show_count
			if show_count:
				tile.counter.text = str(tile.count)
				tile.counter.font_size = count_px
				tile.counter.pixel_size = label_pixel_size
				tile.counter.modulate = style.count_color if style else Color.WHITE
				if style and style.font:
					tile.counter.font = style.font
				var corner := Vector3(tile_size * 0.3, -tile_size * 0.3, _miniature_front())
				tile.counter.position = corner + Vector3(0.0, 0.0, 0.001)
				var bw := _text_width(tile.counter.text, count_px) + count_px * label_pixel_size * 0.5
				tile.badge = _add_instance(Transform3D(Basis.from_scale(Vector3(bw,
					count_px * label_pixel_size * 1.25, 0.002)), points[i] + corner), plate_color)
	for i in range(_shown, _pool.size()):
		_pool[i].visible = false
		_pool[i].index = -1
	for i in range(label_count, _labels.size()):
		_labels[i].visible = false
	var mm := tiles.multimesh
	if mm.instance_count < _transforms.size():
		mm.instance_count = _transforms.size()
	for i in _transforms.size():
		mm.set_instance_transform(i, _transforms[i])
	mm.visible_instance_count = _transforms.size()
	_refresh_colors()
	_update_area()


# A MultiMesh instance (a unit box scaled and placed by [param t]), to upload in _rebuild().
func _add_instance(t: Transform3D, color: Color) -> int:
	_transforms.append(t)
	_colors.append(color)
	return _transforms.size() - 1


# The colour of every tile, badge and plate, from the hovers and the flashes.
func _refresh_colors() -> void:
	if not tiles or not tiles.multimesh or _colors.is_empty():
		return
	var mm := tiles.multimesh
	for i in _shown:
		var tile := _pool[i]
		var c := empty_color if tile.index < 0 else (full_tile_color if tile.full else tile_color)
		if _flash.has(tile.section):
			c = rejected_color
		elif tile.index >= 0 and _is_hovered(tile):
			c = hover_color
		_colors[tile.instance] = c
	for k in _label_plates.size():
		_colors[_label_plates[k]] = rejected_color if _flash.has(_label_sections[k]) \
			else plate_color
	for i in mini(_colors.size(), mm.instance_count):
		mm.set_instance_color(i, _colors[i])


func _is_hovered(tile: Tile) -> bool:
	return tile == _hand_hover or _pointer_hover.values().has(tile)


# The area the fingertip and the laser press: the box around every tile, its front on the faces.
func _update_area() -> void:
	if not area or not area_shape:
		return
	var box := AABB()
	var first := true
	for i in _shown:
		var p := _pool[i].position
		var b := AABB(p - Vector3(tile_size, tile_size, 0.0) * 0.5, Vector3(tile_size, tile_size, 0.0))
		box = b if first else box.merge(b)
		first = false
	for i in _labels.size():
		if _labels[i].visible:
			var p := _labels[i].position
			box = AABB(p, Vector3.ZERO) if first else box.expand(p)
			first = false
	box = box.grow(tile_gap)
	# Rings are centred on the view's origin; rows are centred on it as a block.
	if content:
		content.position = Vector3.ZERO if layout == Layout.RINGS \
			else Vector3(-box.get_center().x, -box.get_center().y, 0.0)
	var size := Vector2(box.size.x, box.size.y)
	area.position = Vector3(box.get_center().x, box.get_center().y, 0.0)
	area.set(&"display_size", size)
	var shape := area_shape.shape as BoxShape3D
	if shape:
		shape.size = Vector3(size.x, size.y, _AREA_DEPTH)
	area_shape.position = Vector3(0.0, 0.0, -_AREA_DEPTH * 0.5)


# Tile [param i] of the pool, made the first time it is needed.
func _tile(i: int) -> Tile:
	while _pool.size() <= i:
		var tile := Tile.new()
		tile.name = "Tile%d" % _pool.size()
		tile.holder = Node3D.new()
		tile.holder.name = "Miniature"
		tile.add_child(tile.holder)
		tile.counter = _new_label(style.count_font_size if style else 22)
		tile.counter.name = "Count"
		tile.counter.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tile.add_child(tile.counter)
		_content().add_child(tile)
		_pool.push_back(tile)
	return _pool[i]


# Section name [param i], made the first time it is needed.
func _label(i: int, font_px: int) -> Label3D:
	while _labels.size() <= i:
		var label := _new_label(font_px)
		label.name = "Section%d" % _labels.size()
		_content().add_child(label)
		_labels.push_back(label)
	var l := _labels[i]
	l.visible = true
	l.font_size = font_px
	l.pixel_size = label_pixel_size
	return l


func _new_label(font_px: int) -> Label3D:
	var label := Label3D.new()
	label.font_size = font_px
	label.pixel_size = label_pixel_size
	label.outline_size = 0
	label.shaded = false
	label.double_sided = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if style and style.font:
		label.font = style.font
	return label


# Width (m) of [param text] at [param font_px] with the label's font.
func _text_width(text: String, font_px: int) -> float:
	var font: Font = style.font if style and style.font else ThemeDB.fallback_font
	if not font:
		return text.length() * font_px * 0.55 * label_pixel_size
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_px).x * label_pixel_size


# How far in front of a tile's face its miniature reaches (the counter goes there).
func _miniature_front() -> float:
	return tile_size * miniature_fill * 0.75


# Shows [param tile]'s item as a miniature: the meshes of the definition, fitted to the tile.
func _set_miniature(tile: Tile) -> void:
	if tile.item != tile.shown_item:
		tile.shown_item = tile.item
		var parts: Array = []
		var data: Array = _miniature_of(tile.item) if tile.item else []
		if not data.is_empty():
			parts = data[0]
		while tile.meshes.size() < parts.size():
			var mi := MeshInstance3D.new()
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			tile.holder.add_child(mi)
			tile.meshes.push_back(mi)
		var centre := (data[1] as AABB).get_center() if not data.is_empty() else Vector3.ZERO
		for k in tile.meshes.size():
			var mi := tile.meshes[k]
			mi.visible = k < parts.size()
			if not mi.visible:
				mi.mesh = null
				continue
			var part: Array = parts[k]
			mi.mesh = part[0]
			mi.transform = Transform3D(Basis(), -centre) * (part[1] as Transform3D)
			mi.material_override = part[3]
			var materials: Array = part[2]
			for m in mi.get_surface_override_material_count():
				mi.set_surface_override_material(m, materials[m] if m < materials.size() else null)
		tile.spin = 0.0
	tile.holder.visible = tile.item != null and not tile.meshes.is_empty() \
		and tile.meshes[0].visible
	_pose_miniature(tile)


func _pose_miniature(tile: Tile) -> void:
	var data: Array = _miniature_of(tile.item) if tile.item else []
	if data.is_empty():
		return
	var extent := (data[1] as AABB).size
	var biggest := maxf(extent.x, maxf(extent.y, extent.z))
	var s := tile_size * miniature_fill / maxf(biggest, 1e-4)
	var turn := Basis(Vector3.UP, tile.spin) * Basis.from_euler(_TILT)
	tile.holder.transform = Transform3D(turn.scaled(Vector3.ONE * s),
		Vector3(0.0, 0.0, tile_size * miniature_fill * 0.35))


# [parts, aabb] of [param item]'s miniature (see _miniatures), read the first time.
static func _miniature_of(item: GXDKItemDefinition) -> Array:
	if _miniatures.has(item):
		return _miniatures[item]
	var parts: Array = []
	var box := AABB()
	if item.miniature_mesh:
		parts.append([item.miniature_mesh, Transform3D(), [], null])
		box = item.miniature_mesh.get_aabb()
	else:
		var packed := item.get_scene()
		var root := packed.instantiate() if packed else null
		if root:
			for n in root.find_children("*", "MeshInstance3D", true, false):
				var mi := n as MeshInstance3D
				if not mi.mesh or not mi.visible:
					continue
				var t := _relative(root, mi)
				var materials: Array = []
				for k in mi.get_surface_override_material_count():
					materials.append(mi.get_surface_override_material(k))
				parts.append([mi.mesh, t, materials, mi.material_override])
				var b := t * mi.mesh.get_aabb()
				box = b if parts.size() == 1 else box.merge(b)
			root.free()
	var data: Array = [parts, box] if not parts.is_empty() else []
	_miniatures[item] = data
	return data


# Transform of [param node] in [param root]'s space (out of the tree).
static func _relative(root: Node, node: Node3D) -> Transform3D:
	var t := Transform3D()
	var n: Node = node
	while n and n != root:
		if n is Node3D:
			t = (n as Node3D).transform * t
		n = n.get_parent()
	return t


func _content() -> Node3D:
	return content if content else self


func _relayout() -> void:
	if is_node_ready() and _open:
		_rebuild()
