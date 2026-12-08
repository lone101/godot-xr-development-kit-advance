#-------------------------------------------------------------------------------
# plugin.gd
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
extends EditorPlugin

const GRAB_POSE_DOCK := \
	"res://addons/gxdk_advance/editor/grab_pose/gxdk_grab_pose_dock.gd"
const FINGER_POSE_DOCK := \
	"res://addons/gxdk_advance/editor/finger_pose/gxdk_finger_pose_dock.gd"
const PHYSICS_MONITOR := \
	"res://addons/gxdk_advance/debug/gxdk_physics_monitor.gd"
const HAND_INSPECTOR_DEBUGGER := \
	"res://addons/gxdk_advance/editor/hand_inspector/gxdk_hand_inspector_debugger.gd"
const PATH_MIGRATION := "res://addons/gxdk_advance/tools/gxdk_path_migration.gd"

var snap_zone_gizmo: EditorNode3DGizmoPlugin
var grab_pose_dock: Control
var finger_pose_dock: Control
var hand_inspector_debugger: EditorDebuggerPlugin

func _enable_plugin():
	# Add autoloads here.
	pass


func _disable_plugin():
	# Remove autoloads here.
	pass


func _enter_tree():
	# Initialization of the plugin goes here.

	snap_zone_gizmo = load("res://addons/gxdk_advance/components/snapping/gxdk_snap_zone_gizmo.gd").new()
	if snap_zone_gizmo:
		add_node_3d_gizmo_plugin(snap_zone_gizmo)

	# Grab pose editor: dock to place the hand and pose the fingers on a GXDKGrabPoint.
	grab_pose_dock = load(GRAB_POSE_DOCK).new()
	grab_pose_dock.setup(self)

	# Finger poses editor: dock to pose the controller fingers on a hand model (P34).
	finger_pose_dock = load(FINGER_POSE_DOCK).new()
	finger_pose_dock.setup(self)

	# Hand inspector: "GXDK Hands" tab of the debugger, fed by GXDKHandInspector in the game.
	hand_inspector_debugger = load(HAND_INSPECTOR_DEBUGGER).new()
	add_debugger_plugin(hand_inspector_debugger)

	# Project > Tools: move a game's paths from the original GXDK's folder (KIT-29).
	var migration = load(PATH_MIGRATION)
	add_tool_menu_item(migration.MENU_NAME, Callable(migration, "open_editor_dialog"))

	# GXDK is tuned for Jolt: warn if the project uses another 3D physics engine.
	var engine_warning: String = load(PHYSICS_MONITOR).get_engine_warning()
	if not engine_warning.is_empty():
		push_warning(engine_warning)


func _exit_tree():
	# Clean-up of the plugin goes here.

	if snap_zone_gizmo:
		remove_node_3d_gizmo_plugin(snap_zone_gizmo)
		snap_zone_gizmo = null

	if grab_pose_dock:
		grab_pose_dock.cleanup()
		grab_pose_dock = null

	if finger_pose_dock:
		finger_pose_dock.cleanup()
		finger_pose_dock = null

	if hand_inspector_debugger:
		remove_debugger_plugin(hand_inspector_debugger)
		hand_inspector_debugger = null

	remove_tool_menu_item(load(PATH_MIGRATION).MENU_NAME)


func _handles(object: Object) -> bool:
	return grab_pose_dock != null and grab_pose_dock.handles(object)


func _forward_3d_gui_input(viewport_camera: Camera3D, event: InputEvent) -> int:
	if grab_pose_dock:
		return grab_pose_dock.forward_3d_gui_input(viewport_camera, event)
	return AFTER_GUI_INPUT_PASS
