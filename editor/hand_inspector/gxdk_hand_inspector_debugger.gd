#-------------------------------------------------------------------------------
# gxdk_hand_inspector_debugger.gd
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
extends EditorDebuggerPlugin

## Adds the "GXDK Hands" tab to Godot's debugger and shows in it the reports that a
## [GXDKHandInspector] in the running game sends (also from the Quest with the remote debugger).
## Registered by [code]plugin.gd[/code] (patch P23).

const VIEW_SCRIPT := preload("gxdk_hand_inspector_view.gd")

var _views: Dictionary[int, Control] = {}


func _has_capture(capture: String) -> bool:
	return capture == "gxdk_hands"


func _capture(message: String, data: Array, session_id: int) -> bool:
	if message != "gxdk_hands:report" or data.is_empty():
		return false
	var view: Control = _views.get(session_id)
	if view:
		view.set_report(data[0])
	return true


func _setup_session(session_id: int) -> void:
	var view: Control = VIEW_SCRIPT.new()
	_views[session_id] = view
	get_session(session_id).add_session_tab(view)
