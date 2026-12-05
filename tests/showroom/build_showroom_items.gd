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
## and saving the item scenes and definitions with a uid.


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
