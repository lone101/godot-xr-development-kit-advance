#-------------------------------------------------------------------------------
# build_showroom_items.gd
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

extends RefCounted

## Pieces of the showroom's inventory station for [code]build_showroom.gd[/code]: cues, icons
## and saving the item scenes and definitions with a uid; and the pull to release station, built
## with the builder's own helpers (kept here for the builder's size).

## Colours of the builder's walls and metal.
const WALL_COLOR := Color(0.62, 0.6, 0.56)
const METAL_COLOR := Color(0.3, 0.3, 0.32)


## A named cue with [param amplitude] and [param duration].
static func cue(amplitude: float, duration := 0.0) -> GXDKCue:
	var c := GXDKCue.new()
	c.amplitude = amplitude
	c.duration = duration
	return c


## A round icon of [param color] (a radial gradient, no image file).
static func icon(color: Color) -> GradientTexture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.8, 1.0])
	gradient.colors = PackedColorArray([color.lightened(0.25), color, Color(color, 0.0)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 64
	texture.height = 64
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture


## The item definition of a row [param d] of the showroom's items
## ([code][id, name, tags, stackable, size, colour, group][/code]) with its [param scene].
static func definition(d: Array, scene: PackedScene) -> GXDKItemDefinition:
	var item := GXDKItemDefinition.new()
	item.id = d[0]
	item.display_name = d[1]
	item.tags.assign(d[2])
	item.stackable = d[3]
	item.max_stack = 5 if d[3] else 1
	item.icon = icon(d[5])
	item.scene = scene
	return item


## [param root_node] packed in a scene.
static func pack(root_node: Node) -> PackedScene:
	var packed := PackedScene.new()
	packed.pack(root_node)
	return packed


## Saves [param resource] to [param path] keeping its uid (a new one the first time), with
## [param write_uids] (the builder's [code]_write_uids(path, uid)[/code]), and registers the uid so
## that the resources saved next find it.
static func save(write_uids: Callable, resource: Resource, path: String) -> Error:
	var uid := ResourceLoader.get_resource_uid(path) if FileAccess.file_exists(path) else -1
	if uid == -1:
		uid = ResourceUID.create_id()
	var error := ResourceSaver.save(resource, path)
	if error == OK:
		error = write_uids.call(path, uid)
	if error == OK:
		if ResourceUID.has_id(uid):
			ResourceUID.set_id(uid, path)
		else:
			ResourceUID.add_id(uid, path)
	else:
		push_error("build_showroom: save failed for %s (%s)" % [path, error_string(error)])
	return error


## A panel welded to a board (patch P51), built with [param b] (the builder): held but locked while
## welded; the button cuts the weld (or welds it again) and then the hand has to pull it 15 cm out
## to tear it off. Next to it, a wide panel that only comes off pulled with both hands (P52).
static func pull_panel(b: Object) -> void:
	var s: Node3D = b._station("PullPanel", Vector3(3.5, 0, -6.5), 0.0, "PULL TO RELEASE",
		"The panel is welded: grab it and it does not move.\n"
		+ "Press the button to cut the weld, then pull the panel 15 cm\n"
		+ "out to tear it off. Let go before and it stays in place.\n"
		+ "The wide panel on the right needs both hands.", Vector3(0.4, 2.2, -0.7))
	b._static_box(s, "Board", Vector3(0.75, 1.1, -0.8), Vector3(2.9, 2.2, 0.1), WALL_COLOR)
	var panel_at := Vector3(-0.2, 1.2, -0.735)
	var panel: RigidBody3D = b._rigid_box("Panel", Vector3(0.4, 0.4, 0.03), METAL_COLOR)
	b._place(s, panel, panel_at)
	b._cues(panel)
	# The weld seam: four thin bars around the panel, shown while it is welded.
	var seam: Node3D = b._unique_node(b._add(s, Node3D.new(), "WeldSeam", panel_at))
	for i in 4:
		var side := i < 2
		var off := -1.0 if i % 2 == 0 else 1.0
		b._mesh(seam, "Bar%d" % (i + 1), b._box_mesh(Vector3(0.012, 0.42, 0.012) if side
			else Vector3(0.42, 0.012, 0.012)), Color(1.0, 0.55, 0.15),
			Vector3(off * 0.205, 0, 0) if side else Vector3(0, off * 0.205, 0))
	var zone: GXDKSnapZone = b._unique_node(b._add(s, GXDKSnapZone.new(), "PanelZone", panel_at))
	zone.detection_mask = GXDKPhysicsLayers.PICKABLE
	zone.radius = 0.06
	zone.initial_body = panel
	zone.recapture_delay = 1.0
	zone.show_preview = true
	zone.grab_locked = true
	zone.pull_release_distance = 0.15
	# The panel's outward normal, in the zone's space: pushing it into the board does nothing.
	zone.pull_direction = Vector3.BACK
	zone.pull_follow = 0.02
	var button: GXDKPressButton = b._press_button(s, "WeldButton", Vector3(0.45, 1.2, -0.73),
		Basis(Vector3.RIGHT, PI * 0.5))
	button.toggle_mode = true
	b._unique_node(b._label(s, "PanelLabel", "-", Vector3(0.45, 1.45, -0.74), 30))
	# The wide panel: not welded, but one hand alone cannot pull it off.
	var wide_at := Vector3(1.45, 1.2, -0.735)
	var wide: RigidBody3D = b._rigid_box("WidePanel", Vector3(0.9, 0.5, 0.03), METAL_COLOR)
	b._place(s, wide, wide_at)
	b._cues(wide)
	var wide_zone: GXDKSnapZone = b._unique_node(b._add(s, GXDKSnapZone.new(), "WidePanelZone",
		wide_at))
	wide_zone.detection_mask = GXDKPhysicsLayers.PICKABLE
	wide_zone.radius = 0.06
	wide_zone.initial_body = wide
	wide_zone.recapture_delay = 1.0
	wide_zone.show_preview = true
	wide_zone.pull_release_distance = 0.15
	wide_zone.pull_direction = Vector3.BACK
	wide_zone.pull_follow = 0.02
	wide_zone.pull_hands_required = 2
	b._unique_node(b._label(s, "WidePanelLabel", "-", Vector3(1.45, 1.6, -0.74), 30))
