#-------------------------------------------------------------------------------
# gxdk_frame_limited_sub_viewport.gd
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
class_name GXDKFrameLimitedSubViewport
extends SubViewport

#region Export variables
## Target FPS:[br]
## Set to 0 to disable updates[br]
## Set to -1 to always update[br]
## This does not guarantee FPS[br]
## With [member update_on_change] it is the most renders a second (-1: no limit, at most one a
## frame).
@export_range(-1, 240, 1) var target_fps: int = 30:
	set(value):
		target_fps = value
		if is_inside_tree():
			_apply_update_mode()

## GXDK Advance (P46): off (as upstream), it renders every [code]1 / target_fps[/code] seconds
## whether or not anything changed. On, it renders only when a [CanvasItem] inside redraws,
## moves, resizes, shows, hides, enters or leaves, when the viewport is resized and on
## [method request_update] (the [GXDKUI2Din3D] panel calls it on a pointer press or release), at
## most [member target_fps] times a second. It does not see a change of
## [member CanvasItem.modulate] or [member CanvasItem.self_modulate], a [Node2D] that moves, a
## shader that uses [code]TIME[/code] or whose parameters change, or the frames of an
## [AnimatedTexture], a video or another viewport's texture: call [method request_update] after
## them, or leave it off for such content (KIT-52). In the editor it always renders as if off.
@export var update_on_change: bool = false:
	set(value):
		update_on_change = value
		if is_inside_tree():
			_apply_update_mode()
#endregion

#region Private variables
var _time_passed: float = 0.0
# GXDK Advance (P46): on demand.
var _dirty: bool = false
var _cooling: bool = false
var _watching: bool = false
# Renders this script has asked for (UPDATE_ONCE), for the tests and measurements.
var _update_requests: int = 0
#endregion


#region Public functions
## GXDK Advance (P46): with [member update_on_change], renders the viewport now, or as soon as
## [member target_fps] allows. Call it after a change the viewport cannot see. Without it, it does
## nothing: the viewport renders anyway.
func request_update() -> void:
	if not _on_demand() or target_fps == 0:
		return
	_dirty = true
	if not _cooling:
		_render_now()
#endregion

#region Private functions
# Update our properties
func _validate_property(property) -> void:
	if property.name == "render_target_update_mode":
		# GXDK Advance (P38): set by this script every frame (UPDATE_ONCE, then the renderer
		# puts DISABLED), so it is not saved: Godot 4.8 saved whichever it found.
		property.usage = PROPERTY_USAGE_NONE


func _ready() -> void:
	_apply_update_mode()


func _process(delta: float) -> void:
	if target_fps == 0:
		return

	# GXDK Advance (P46): on demand, it processes only while a render waits for the limit.
	if _on_demand():
		_time_passed += delta
		if target_fps > 0 and _time_passed < 1.0 / float(target_fps):
			return
		if _dirty:
			_render_now()
		else:
			_cooling = false
			set_process(false)
		return

	_time_passed += delta
	var target_time = (1.0 / float(target_fps))
	if _time_passed >= target_time:
		render_target_update_mode = SubViewport.UPDATE_ONCE
		_update_requests += 1
		_time_passed = fmod(0.0, target_time)


# GXDK Advance (P46): sets the viewport up for its mode (upstream did only the else branch).
func _apply_update_mode() -> void:
	if _on_demand():
		if not _watching:
			_watching = true
			_watch(self)
			size_changed.connect(request_update)
		_cooling = false
		_dirty = false
		if target_fps == 0:
			render_target_update_mode = SubViewport.UPDATE_DISABLED
			set_process(false)
		else:
			_render_now()
	else:
		set_process(true)
		render_target_update_mode = SubViewport.UPDATE_ONCE if target_fps >= 0 else SubViewport.UPDATE_ALWAYS


func _on_demand() -> bool:
	return update_on_change and not Engine.is_editor_hint()


# Renders once and waits 1 / target_fps before the next one.
func _render_now() -> void:
	_dirty = false
	_cooling = true
	_time_passed = 0.0
	render_target_update_mode = SubViewport.UPDATE_ONCE
	_update_requests += 1
	set_process(true)


# Listens to [param node] and everything below it (the ones that enter later as they arrive).
func _watch(node: Node) -> void:
	if not node.child_entered_tree.is_connected(_on_child_entered):
		node.child_entered_tree.connect(_on_child_entered)
		node.child_exiting_tree.connect(_on_child_exiting)
		var item := node as CanvasItem
		if item:
			item.draw.connect(_on_content_changed)
			item.item_rect_changed.connect(_on_content_changed)
			item.visibility_changed.connect(_on_content_changed)
	for child in node.get_children(true):
		_watch(child)


func _unwatch(node: Node) -> void:
	if node.child_entered_tree.is_connected(_on_child_entered):
		node.child_entered_tree.disconnect(_on_child_entered)
		node.child_exiting_tree.disconnect(_on_child_exiting)
		var item := node as CanvasItem
		if item:
			item.draw.disconnect(_on_content_changed)
			item.item_rect_changed.disconnect(_on_content_changed)
			item.visibility_changed.disconnect(_on_content_changed)
	for child in node.get_children(true):
		_unwatch(child)


func _on_child_entered(node: Node) -> void:
	# Its own children enter after it and report to it.
	_watch(node)
	_on_content_changed()


func _on_child_exiting(node: Node) -> void:
	# It may be moved somewhere else: forget it (it is watched again if it comes back).
	_unwatch(node)
	_on_content_changed()


func _on_content_changed() -> void:
	if update_on_change:
		request_update()


# Pass through input events
func _input(event):
	if Engine.is_editor_hint():
		return

	# For now we only forward key events.
	if event is InputEventKey:
		push_input(event)


# Pass through input events
func _unhandled_input(event):
	if Engine.is_editor_hint():
		return

	# For now we only forward key events.
	if event is InputEventKey:
		push_input(event)
#endregion
