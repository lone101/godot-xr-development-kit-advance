#-------------------------------------------------------------------------------
# gxdk_finger_pose_view.gd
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
extends RefCounted

## Editor only: how the "GXDK Finger Poses" dock centres the editor's 3D view on the hands
## ([code]focus_view()[/code] of [code]gxdk_finger_pose_dock.gd[/code]). It has no
## [code]class_name[/code]: it only exists in the editor.


#region Public functions
## The editor's "Focus Selection" entry of each 3D viewport in sight (of the first one if none
## is): [code][popup, id, viewport][/code]. The editor has no function for it; the entry is
## found by its shortcut's name, which is not translated.
static func focus_entries() -> Array:
	var all := []
	var in_sight := []
	for i in 4:
		var view: Node = EditorInterface.get_editor_viewport_3d(i)
		while view != null and view.get_class() != "Node3DEditorViewport":
			view = view.get_parent()
		if view == null:
			continue
		for button: MenuButton in view.find_children("*", "MenuButton", true, false):
			var popup := button.get_popup()
			for item in popup.item_count:
				var shortcut := popup.get_item_shortcut(item)
				if shortcut != null and shortcut.resource_name == "Focus Selection":
					var entry := [popup, popup.get_item_id(item), view]
					all.append(entry)
					if (view as Control).is_visible_in_tree():
						in_sight.append(entry)
	return in_sight if not in_sight.is_empty() else all.slice(0, 1)


## Brings the editor 3D viewport [param view], once it has centred on [param center], to
## [param distance] from it. The editor only lets the view's distance be scaled, with a pinch
## gesture on the viewport's input surface: the distance is read from its camera when it stops.
static func zoom_view(tree: SceneTree, view: Control, center: Vector3, distance: float) -> void:
	var sub := view.find_children("*", "SubViewport", true, false)
	var camera: Camera3D = (sub[0] as SubViewport).get_camera_3d() if not sub.is_empty() else null
	var surface: Control = null
	for c in view.get_children():
		if c.get_class() == "Control" and c.has_signal("gui_input"):
			surface = c
			break
	if camera == null or surface == null:
		return
	var last := camera.global_position
	var still := 0
	for i in 90:
		await tree.process_frame
		if not is_instance_valid(camera) or not is_instance_valid(surface):
			return
		still = still + 1 if camera.global_position.distance_to(last) < 1e-4 else 0
		last = camera.global_position
		if still >= 3 and i >= 5:
			break
	var current := last.distance_to(center)
	if current < 1e-3 or absf(current - distance) < distance * 0.02:
		return
	var pinch := InputEventMagnifyGesture.new()
	pinch.factor = current / distance
	surface.gui_input.emit(pinch)
#endregion
