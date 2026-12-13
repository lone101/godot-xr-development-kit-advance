#-------------------------------------------------------------------------------
# gxdk_grab_pose_dock.gd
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
extends VBoxContainer

## The editor's "GXDK Grab Pose" dock: decides how the hand grabs an object.
##
## It works on the [GXDKGrabPoint] children of a grabbable object ([PhysicsBody3D], also
## [GXDKHandle]) in the scene where it is. Opening its tab with the object (or one of its points)
## selected enters the [b]edit mode[/b]: the object stays still and what is edited is the hand.
## The solver measures the object's visible meshes ([method GXDKGrabSurface.from_meshes]; the
## game's collision shapes are not changed), a preview hand shows the pose and the point gets
## handles ([code]gxdk_grab_pose_gizmo.gd[/code]): the pick point, where the palm rests, slides
## over the surface, and the fingertips and middle joints close and spread each finger. The hand
## is also moved and turned with Godot's own gizmo (W, E) or the dock's buttons, and each finger
## with its sliders. [b]Apply[/b] saves the scene and leaves the edit mode; [b]Reset[/b] brings
## back the grab as it was when the edit mode started. Leaving the tab or selecting another node
## also leaves it. Everything has undo and redo.[br]
## [code]plugin.gd[/code] creates and registers it (patch P9), passing it [method handles] and
## [method forward_3d_gui_input]. It has no [code]class_name[/code]: it only exists in the editor.


#region Constants
const HAND_NAMES: Array[String] = ["Left", "Right", "Both (left hand pose)"]
const FINGER_LABELS: Array[String] = ["Thumb", "Index", "Middle", "Ring", "Little"]
## Name of each finger slider: spread and the three joints.
const SLIDER_LABELS: Array = [
	["Spread (flex)", "Towards fingers", "Base", "Tip"],
	["Spread", "Base", "Middle", "Tip"],
]
## Limits (degrees) of the sliders, the same as [GXDKFingerPoses]'.
const SLIDER_RANGES: Array = [
	[Vector2(-20, 20), Vector2(-10, 90), Vector2(0, 90), Vector2(0, 90)],
	[Vector2(-20, 20), Vector2(-10, 90), Vector2(0, 90), Vector2(0, 90)],
]
## How often (s) it checks whether the hand moved to update the contacts.
const REFRESH_TIME := 0.25
const GIZMO := "res://addons/gxdk_advance/editor/grab_pose/gxdk_grab_pose_gizmo.gd"
#endregion


#region Private variables
var _plugin: EditorPlugin
var _body: PhysicsBody3D
var _point: GXDKGrabPoint
var _picking := false
var _refresh_timer := 0.0
var _last_state: Array = []
# Edit mode.
var _editing := false
var _session_body: PhysicsBody3D
var _closed_body: Object
var _snapshot: Array = []
var _surface: GXDKGrabSurface
var _surface_xform := Transform3D()
# The viewport side: handles and preview hand (gxdk_grab_pose_gizmo.gd).
var _gizmo: EditorNode3DGizmoPlugin

var _title: Label
var _mode: Label
var _edit_button: Button
var _apply_button: Button
var _reset_button: Button
var _surface_label: Label
var _points: OptionButton
var _hand: OptionButton
var _pick_button: Button
var _solve_button: Button
var _palm_gap: EditorSpinSlider
var _finger_gap: EditorSpinSlider
var _report: RichTextLabel
var _message: RichTextLabel
var _content: Control
# Per finger: [CheckBox, spread, base, middle, tip].
var _finger_controls: Array = []
#endregion


#region Public functions
## Sets up the dock in the editor: adds it as a dock, registers its gizmo and listens to the
## selection.
func setup(plugin: EditorPlugin) -> void:
	_plugin = plugin
	name = "GXDK Grab Pose"
	_build()
	plugin.add_control_to_dock(EditorPlugin.DOCK_SLOT_RIGHT_UL, self)
	_gizmo = load(GIZMO).new(self, plugin)
	plugin.add_node_3d_gizmo_plugin(_gizmo)
	EditorInterface.get_selection().selection_changed.connect(_on_selection_changed)
	plugin.get_undo_redo().version_changed.connect(_sync)
	plugin.scene_changed.connect(_on_scene_changed)
	visibility_changed.connect(_on_visibility_changed)
	_on_selection_changed()


## Removes the dock and its gizmo from the editor and frees it.
func cleanup() -> void:
	_end_session()
	var selection := EditorInterface.get_selection()
	if selection.selection_changed.is_connected(_on_selection_changed):
		selection.selection_changed.disconnect(_on_selection_changed)
	if _plugin:
		var undo := _plugin.get_undo_redo()
		if undo.version_changed.is_connected(_sync):
			undo.version_changed.disconnect(_sync)
		if _plugin.scene_changed.is_connected(_on_scene_changed):
			_plugin.scene_changed.disconnect(_on_scene_changed)
		if _gizmo:
			_plugin.remove_node_3d_gizmo_plugin(_gizmo)
		_plugin.remove_control_from_docks(self)
	_gizmo = null
	GXDKGrabSurface.clear_mesh_cache()
	queue_free()


## For [method EditorPlugin._handles]: grab points and physics bodies, only while the dock's tab
## is open. With the tab closed the editor does not route anything through the dock.
func handles(object: Object) -> bool:
	return is_visible_in_tree() and (object is GXDKGrabPoint or object is PhysicsBody3D)


## For [method EditorPlugin._forward_3d_gui_input]: with "Pick point" active, the left click in
## the viewport places the hand where it hits the object and Escape cancels it.
func forward_3d_gui_input(camera: Camera3D, event: InputEvent) -> int:
	if not _picking:
		return EditorPlugin.AFTER_GUI_INPUT_PASS
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_set_picking(false)
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			pick_at(camera, event.position)
		return EditorPlugin.AFTER_GUI_INPUT_STOP
	return EditorPlugin.AFTER_GUI_INPUT_PASS


## Object and grab point the dock works with.
func edit(body: PhysicsBody3D, point: GXDKGrabPoint) -> void:
	_body = body
	_point = point
	_update_session()
	_sync()


## Returns [code]true[/code] while the dock is in the edit mode.
func is_editing() -> bool:
	return _editing


# Enters the edit mode again after apply() (the "Edit" button).
func _start_editing() -> void:
	_closed_body = null
	_update_session()
	_sync()


## Leaves the edit mode and saves the scene: the grab points, their transforms and their poses
## are kept as they are. Returns the result of [method EditorInterface.save_scene].
func apply() -> Error:
	if not _is_valid_body():
		return ERR_UNCONFIGURED
	_closed_body = _body
	_end_session()
	var err := EditorInterface.save_scene()
	if err == OK:
		_set_status("Applied: the grab is saved. Press 'Edit' to change it again.", false)
	else:
		_set_status("Applied, but the scene could not be saved (error %d): save it with Ctrl+S."
			% err, true)
	_sync()
	return err


## Brings the grab points back to how they were when the edit mode started (transform, hand and
## poses) and removes the points created since then, in one undo step.
func reset() -> void:
	if not _editing or not _is_valid_body():
		return
	var undo := _plugin.get_undo_redo()
	undo.create_action("GXDK: Reset grab", UndoRedo.MERGE_DISABLE, _body)
	var kept: Array[GXDKGrabPoint] = []
	for s: Array in _snapshot:
		var p: GXDKGrabPoint = s[0]
		if not is_instance_valid(p) or p.get_parent() != _body:
			continue
		kept.append(p)
		undo.add_do_property(p, "transform", s[1])
		undo.add_undo_property(p, "transform", p.transform)
		var original: GXDKFingerPoses = s[2]
		var copy: GXDKFingerPoses = s[3]
		var poses: GXDKFingerPoses = original if _gizmo.is_shared(original) \
			else (copy.duplicate() if copy else null)
		undo.add_do_property(p, "finger_poses", poses)
		undo.add_undo_property(p, "finger_poses", p.finger_poses)
		undo.add_do_property(p, "left_hand", s[4])
		undo.add_undo_property(p, "left_hand", p.left_hand)
		undo.add_do_property(p, "right_hand", s[5])
		undo.add_undo_property(p, "right_hand", p.right_hand)
	for p in _grab_points(_body):
		if not p in kept:
			undo.add_do_method(_body, "remove_child", p)
			undo.add_undo_method(_body, "add_child", p, true)
			undo.add_undo_property(p, "owner", p.owner)
			undo.add_undo_reference(p)
	undo.commit_action()
	if not _point or not _point in kept:
		_point = kept[0] if not kept.is_empty() else null
	# Without points left, the object is selected: the edit mode goes on.
	_select(_point if _point else _body)
	_set_status("Reset: the grab is back to how it was when the edit mode started.", false)
	_sync()


## Marks the point of the surface under [param screen_position] of [param camera]'s viewport:
## places the hand and closes the fingers (it creates a grab point if there is none). Returns
## [code]true[/code] if the ray hit the object.
func pick_at(camera: Camera3D, screen_position: Vector2) -> bool:
	_set_picking(false)
	if not _is_valid_body():
		return false
	var from := camera.project_ray_origin(screen_position)
	var to := from + camera.project_ray_normal(screen_position) * maxf(camera.far, 10.0)
	var hit := _get_surface().intersect_ray(from, to)
	if hit.is_empty():
		_set_status("The click does not hit %s." % _body.name, true)
		return false
	var normal: Vector3 = hit["normal"]
	if normal.is_zero_approx():
		normal = -camera.project_ray_normal(screen_position)
	var reference := _point.global_basis if _point else camera.global_basis
	place_hand(hit["position"], normal, reference)
	return true


## Places the hand at [param point] (global) against [param normal] and closes the fingers, like
## a click with "Pick point". [param reference] decides the turn (the thumb, towards its Y).
func place_hand(point: Vector3, normal: Vector3, reference: Basis) -> void:
	if not _is_valid_body():
		return
	var hand := _hand_of(_point) if _point else (_hand.selected if _hand.selected < 2 else 0)
	var solver := make_solver(hand)
	# The same computation as GXDKFingerPoseSolver.solve_grab_point(), with undo and redo.
	var pose := solver.solve_grab_pose(_body, point, normal, reference,
		_point.finger_poses if _point else null, _get_surface())
	if pose.is_empty():
		_set_status("%s has no visible mesh or collision shapes to grab." % _body.name, true)
		return
	var target := _point
	var undo := _plugin.get_undo_redo()
	undo.create_action("GXDK: Place hand", UndoRedo.MERGE_DISABLE, _body)
	if not target:
		target = _new_point(undo, _hand.selected if _hand.selected < 2 else 0)
	_do_transform(undo, target, pose["transform"])
	_do_poses(undo, target, pose["finger_poses"])
	undo.commit_action()
	_point = target
	_select(target)
	_show_report(solver.get_report())


## Solves the fingers again with the hand where it is.
func solve_fingers() -> void:
	if not _point or not _is_valid_body():
		return
	var solver := make_solver(_hand_of(_point))
	var poses := solver.solve(_get_surface(), _point.global_transform, _point.finger_poses)
	var undo := _plugin.get_undo_redo()
	undo.create_action("GXDK: Solve fingers", UndoRedo.MERGE_DISABLE, _point)
	_do_poses(undo, _point, poses)
	undo.commit_action()
	_show_report(solver.get_report())


## Creates, for the other hand, the mirrored grab point (the object's X = 0 plane), with the same
## poses.
func mirror_point() -> void:
	if not _point or not _is_valid_body() or _point.get_parent() != _body:
		return
	var undo := _plugin.get_undo_redo()
	undo.create_action("GXDK: Mirror grab point", UndoRedo.MERGE_DISABLE, _body)
	var other := _new_point(undo, 1 - _hand_of(_point))
	undo.add_do_property(other, "transform",
		GXDKFingerPoseSolver.mirror_transform(_point.transform))
	undo.add_do_property(other, "finger_poses",
		_point.finger_poses.duplicate() if _point.finger_poses else null)
	undo.commit_action()
	_point = other
	_select(other)


## Changes the grab point's hand; the palm stays where it was, facing the same way, and the
## fingers are solved again. [param hand]: 0 left, 1 right, 2 both.
func set_hand(hand: int) -> void:
	if not _point:
		return
	var before := _hand_of(_point)
	var undo := _plugin.get_undo_redo()
	undo.create_action("GXDK: Grab point hand", UndoRedo.MERGE_DISABLE, _point)
	undo.add_do_property(_point, "left_hand", hand != 1)
	undo.add_do_property(_point, "right_hand", hand != 0)
	undo.add_undo_property(_point, "left_hand", _point.left_hand)
	undo.add_undo_property(_point, "right_hand", _point.right_hand)
	var after := 0 if hand != 1 else 1
	if after != before and _is_valid_body():
		# Half a turn about the knuckles: the other hand's palm faces the same side.
		var old_solver := make_solver(before)
		var solver := make_solver(after)
		var g := _point.global_transform
		var palm := g * old_solver.get_palm_point()
		var b := g.basis * Basis(Vector3.UP, PI)
		var xform := Transform3D(b, palm - b * solver.get_palm_point())
		_do_transform(undo, _point, xform)
		_do_poses(undo, _point, solver.solve(_get_surface(), xform, _point.finger_poses))
	undo.commit_action()


## Turns the hand [param degrees] degrees about the palm's normal, around its centre.
func rotate_hand(degrees: float) -> void:
	if not _point:
		return
	var solver := make_solver(_hand_of(_point))
	var g := _point.global_transform
	var pivot := g * solver.get_palm_point()
	var axis := (g.basis * solver.get_palm_normal()).normalized()
	var r := Transform3D(Basis(axis, deg_to_rad(degrees)), Vector3.ZERO)
	var xform := Transform3D(r.basis * g.basis, pivot + r.basis * (g.origin - pivot))
	var undo := _plugin.get_undo_redo()
	undo.create_action("GXDK: Rotate hand", UndoRedo.MERGE_ENDS, _point)
	_do_transform(undo, _point, xform)
	undo.commit_action()


## Brings the palm closer (negative) or further [param meters] along its normal.
func move_hand(meters: float) -> void:
	if not _point:
		return
	var solver := make_solver(_hand_of(_point))
	var g := _point.global_transform
	var xform := Transform3D(g.basis, g.origin - g.basis * solver.get_palm_normal() * meters)
	var undo := _plugin.get_undo_redo()
	undo.create_action("GXDK: Move hand", UndoRedo.MERGE_ENDS, _point)
	_do_transform(undo, _point, xform)
	undo.commit_action()


## Sets a value (radians, or bool for [code]*_enabled[/code]) in the grab point's poses; if the
## poses are a shared file, it copies them into the scene first.
func set_pose_value(property: String, value: Variant) -> void:
	if not _point:
		return
	var poses: GXDKFingerPoses = _gizmo.own_poses(_point)
	var undo := _plugin.get_undo_redo()
	undo.create_action("GXDK: Adjust %s" % property, UndoRedo.MERGE_ENDS, poses)
	undo.add_do_property(poses, property, value)
	undo.add_undo_property(poses, property, poses.get(property))
	undo.commit_action()


## Grab point the dock works with.
func get_point() -> GXDKGrabPoint:
	return _point


## Surface the solver measures: the object's visible meshes (see
## [method GXDKGrabSurface.from_meshes]), measured once per edit mode.
func get_surface() -> GXDKGrabSurface:
	return _get_surface()


## Text of the last message and the contacts report (without formatting).
func get_report_text() -> String:
	if not _report:
		return ""
	return _message.get_parsed_text() + "\n" + _report.get_parsed_text()


## Solver for [param hand] (0 left, 1 right) with the dock's gaps.
func make_solver(hand: int) -> GXDKFingerPoseSolver:
	var s := GXDKFingerPoseSolver.create(hand)
	s.palm_clearance = _palm_gap.value / 1000.0
	s.contact_margin = _finger_gap.value / 1000.0
	return s


#endregion


#region Private functions
func _process(delta: float) -> void:
	if not _editing or not _point or not is_instance_valid(_point):
		return
	_refresh_timer -= delta
	if _refresh_timer > 0.0:
		return
	_refresh_timer = REFRESH_TIME
	# The values themselves, compared as they are (fork issue #90: it built a string of all of
	# them).
	var state: Array = [_point.global_transform, _point.left_hand, _point.finger_poses]
	_add_poses_state(_point.finger_poses, state)
	if state != _last_state:
		_last_state = state
		_sync_fingers()
		_show_distances()
		_update_preview()
		_point.update_gizmos()


func _build() -> void:
	custom_minimum_size = Vector2(260, 0)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	_title = Label.new()
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_title)
	_mode = Label.new()
	_mode.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_mode)
	var row := HBoxContainer.new()
	box.add_child(row)
	_edit_button = _button(row, "Edit", "Enter the edit mode again", _start_editing)
	_apply_button = _button(row, "Apply", "Keep the grab as it is, save the scene and leave the "
		+ "edit mode", func() -> void: apply())
	_reset_button = _button(row, "Reset", "Bring the grab back to how it was when the edit mode "
		+ "started", reset)
	_message = _rich_text(box)
	_content = VBoxContainer.new()
	box.add_child(_content)

	_surface_label = Label.new()
	_surface_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_surface_label.add_theme_color_override("font_color",
		get_theme_color("font_disabled_color", "Editor"))
	_content.add_child(_surface_label)

	row = _row(_content, "Point")
	_points = OptionButton.new()
	_points.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_points.item_selected.connect(_on_point_selected)
	row.add_child(_points)
	_button(row, "New", "Add a GXDKGrabPoint to the object", _on_new_point)

	row = _row(_content, "Hand")
	_hand = OptionButton.new()
	for h in HAND_NAMES:
		_hand.add_item(h)
	_hand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hand.item_selected.connect(set_hand)
	row.add_child(_hand)
	_button(row, "Mirror", "Create the point of the other hand, mirrored in the X = 0 plane",
		mirror_point)

	row = HBoxContainer.new()
	_content.add_child(row)
	_pick_button = _button(row, "Pick point",
		"Click the surface of the object in the 3D view (Escape cancels)", _on_pick_toggled)
	_pick_button.toggle_mode = true
	_solve_button = _button(row, "Solve fingers", "Close the fingers until they touch the object",
		solve_fingers)

	_section(_content, "Solver")
	_palm_gap = _slider(_content, "Palm gap", 0, 20, 4, " mm")
	_finger_gap = _slider(_content, "Finger gap", -5, 10, 1, " mm")

	_section(_content, "Hand (also with the gizmo: W move, E rotate)")
	row = HBoxContainer.new()
	_content.add_child(row)
	_button(row, "↺ 15°", "Rotate the hand around the palm normal", rotate_hand.bind(15.0))
	_button(row, "↻ 15°", "Rotate the hand around the palm normal", rotate_hand.bind(-15.0))
	_button(row, "Closer", "Move the palm 1 mm closer", move_hand.bind(-0.001))
	_button(row, "Away", "Move the palm 1 mm away", move_hand.bind(0.001))

	_section(_content, "Fingers (degrees; also with the handles)")
	for f in 5:
		_build_finger(f)

	_section(_content, "Contacts")
	_report = _rich_text(_content)


func _build_finger(f: int) -> void:
	var check := CheckBox.new()
	check.text = FINGER_LABELS[f]
	check.toggled.connect(func(on: bool) -> void:
		set_pose_value(GXDKFingerPoseSolver.ENABLED_PROPERTIES[f], on))
	_content.add_child(check)
	var controls := [check]
	var row := 0 if f == 0 else 1
	var props := [GXDKFingerPoseSolver.SPREAD_PROPERTIES[f]]
	props.append_array(GXDKFingerPoseSolver.CURL_PROPERTIES[f])
	for i in 4:
		var range_deg: Vector2 = SLIDER_RANGES[row][i]
		var s := _slider(_content, SLIDER_LABELS[row][i], range_deg.x, range_deg.y, 0, "°")
		var prop: String = props[i]
		s.value_changed.connect(func(v: float) -> void: set_pose_value(prop, deg_to_rad(v)))
		controls.append(s)
	_finger_controls.append(controls)


func _rich_text(parent: Control) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(r)
	return r


func _row(parent: Control, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = text
	l.custom_minimum_size.x = 48
	row.add_child(l)
	return row


func _section(parent: Control, text: String) -> void:
	parent.add_child(HSeparator.new())
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", get_theme_color("accent_color", "Editor"))
	parent.add_child(l)


func _button(parent: Control, text: String, tooltip: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tooltip
	b.pressed.connect(callback)
	parent.add_child(b)
	return b


func _slider(parent: Control, text: String, min_value: float, max_value: float, value: float,
		suffix: String) -> EditorSpinSlider:
	var s := EditorSpinSlider.new()
	s.label = text
	s.min_value = min_value
	s.max_value = max_value
	s.step = 0.1 if suffix == "°" else 0.5
	s.suffix = suffix
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(s)
	return s


func _on_selection_changed() -> void:
	var nodes := EditorInterface.get_selection().get_selected_nodes()
	var node: Node = nodes[0] if nodes.size() == 1 else null
	# A part of the object (its mesh, its shape) counts as the object.
	if _is_valid_body() and node and node != _body and _body.is_ancestor_of(node) \
			and not node is GXDKGrabPoint and not _is_inside_point(node):
		node = _body
	if node is GXDKGrabPoint:
		var parent := node.get_parent()
		edit(parent as PhysicsBody3D if parent is PhysicsBody3D else null, node)
		return
	if node is PhysicsBody3D:
		if node != _closed_body:
			_closed_body = null
		if _editing and node == _body and _point and is_instance_valid(_point):
			# The object stays still in the edit mode: the selection goes back to the hand.
			_set_status("The object stays still while you edit its grab: move or turn the hand " \
				+ "(its gizmo, W / E) or drag the handles. Leave this tab to move the object.",
				false)
			_select.call_deferred(_point)
			return
		var keep := _point if _point and is_instance_valid(_point) \
			and _point.get_parent() == node else null
		var points := _grab_points(node)
		edit(node, keep if keep else (points[0] if not points.is_empty() else null))
		return
	_closed_body = null
	edit(null, null)


func _on_scene_changed(_root: Node) -> void:
	_end_session()
	_closed_body = null
	_on_selection_changed()


func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_closed_body = null
	_update_session()
	_sync()


func _on_point_selected(index: int) -> void:
	var points := _grab_points(_body)
	if index >= 0 and index < points.size():
		_point = points[index]
		_select(_point)


func _on_new_point() -> void:
	if not _is_valid_body():
		return
	var undo := _plugin.get_undo_redo()
	undo.create_action("GXDK: New grab point", UndoRedo.MERGE_DISABLE, _body)
	var p := _new_point(undo, _hand.selected if _point else 0)
	undo.commit_action()
	_point = p
	_select(p)
	_set_status("New point: press 'Pick point' and click the object.", false)


func _on_pick_toggled() -> void:
	_set_picking(_pick_button.button_pressed)


func _set_picking(on: bool) -> void:
	_picking = on and _editing and _is_valid_body()
	if _pick_button:
		_pick_button.set_pressed_no_signal(_picking)
	if _picking:
		_set_status("Click the object in the 3D view (Escape cancels).", false)


# Enters or leaves the edit mode: it is on while the tab is open with an object selected, until
# Apply.
func _update_session() -> void:
	var want := is_visible_in_tree() and _is_valid_body() and _body != _closed_body
	if _editing and (not want or _session_body != _body):
		_end_session()
	if want and not _editing:
		_begin_session()
	_update_preview()


func _update_preview() -> void:
	if _gizmo:
		_gizmo.update_preview(_point if _editing and _point and is_instance_valid(_point) \
			else null)


func _begin_session() -> void:
	_editing = true
	_session_body = _body
	_snapshot.clear()
	for p in _grab_points(_body):
		_snapshot.append([p, p.transform, p.finger_poses,
			p.finger_poses.duplicate() if p.finger_poses else null, p.left_hand, p.right_hand])
	_surface = null
	_get_surface()
	# The editor asks handles() again, so the viewport's clicks reach the dock (Pick point).
	var target: Node = _point if _point and is_instance_valid(_point) else _body
	EditorInterface.edit_node.call_deferred(target)
	if _point:
		_point.update_gizmos()
	_set_status("Edit mode: the object stays still. Move or turn the hand (W / E), drag the " \
		+ "handles (orange: pick point; blue: fingertips; pink: spread) or press 'Pick point'. " \
		+ "Apply saves; Reset goes back.", false)


func _end_session() -> void:
	if not _editing:
		return
	_editing = false
	_session_body = null
	_set_picking(false)
	_snapshot.clear()
	_surface = null
	_update_preview()
	if _point and is_instance_valid(_point):
		_point.update_gizmos()


func _get_surface() -> GXDKGrabSurface:
	if not _is_valid_body():
		return GXDKGrabSurface.from_body(null)
	if _surface and _surface.body == _body \
			and _surface_xform.is_equal_approx(_body.global_transform):
		return _surface
	_surface = GXDKGrabSurface.from_meshes(_body)
	_surface_xform = _body.global_transform
	_update_surface_label()
	return _surface


func _update_surface_label() -> void:
	if not _surface_label:
		return
	if not _surface or _surface.is_empty():
		_surface_label.text = "Solver surface: none (no visible mesh or collision shape)."
	elif _surface.get_mesh_count() > 0:
		_surface_label.text = ("Solver surface: the visible mesh (%d mesh(es)), fitted for the " \
			+ "solver only; the collision shapes of the game are not changed.") \
			% _surface.get_mesh_count()
	else:
		_surface_label.text = "Solver surface: the collision shapes (no visible mesh)."


func _sync() -> void:
	if not _title:
		return
	if _point and not is_instance_valid(_point):
		_point = null
	if _body and not is_instance_valid(_body):
		_body = null
		_point = null
	if not _body:
		_title.text = "Select a grabbable object (a PhysicsBody3D, such as a RigidBody3D or " \
			+ "a GXDKHandle) or one of its GXDKGrabPoint nodes."
		_mode.text = ""
		_content.visible = false
		_edit_button.visible = false
		_apply_button.visible = false
		_reset_button.visible = false
		_set_picking(false)
		return
	_title.text = "%s (%s)" % [_body.name, _body.get_class()]
	if _point is GXDKShapeGrabPoint:
		_title.text += "\nNote: with the avatar, a GXDKShapeGrabPoint places the hand by itself."
	_mode.text = "EDIT MODE: the object stays still, the hand is edited." if _editing \
		else "Not editing. Press 'Edit' to change the grab."
	_mode.add_theme_color_override("font_color", get_theme_color("warning_color", "Editor") \
		if _editing else get_theme_color("font_disabled_color", "Editor"))
	_content.visible = _editing
	_edit_button.visible = not _editing
	_apply_button.visible = _editing
	_reset_button.visible = _editing
	_update_surface_label()
	_points.clear()
	var points := _grab_points(_body)
	for p in points:
		_points.add_item("%s (%s)" % [p.name, _hand_text(p)])
	_points.selected = points.find(_point)
	var has_point := _point != null
	_hand.disabled = not has_point
	_solve_button.disabled = not has_point
	if has_point:
		_hand.selected = 2 if _point.left_hand and _point.right_hand else (0 if _point.left_hand \
			else 1)
	_sync_fingers()
	_last_state = []


func _sync_fingers() -> void:
	var poses := _point.finger_poses if _point else null
	for f in _finger_controls.size():
		var controls: Array = _finger_controls[f]
		var enabled: bool = poses.get(GXDKFingerPoseSolver.ENABLED_PROPERTIES[f]) if poses \
			else false
		(controls[0] as CheckBox).set_pressed_no_signal(enabled)
		var props := [GXDKFingerPoseSolver.SPREAD_PROPERTIES[f]]
		props.append_array(GXDKFingerPoseSolver.CURL_PROPERTIES[f])
		for i in 4:
			var s: EditorSpinSlider = controls[i + 1]
			s.read_only = not enabled
			if poses:
				s.set_value_no_signal(rad_to_deg(poses.get(props[i])))


func _show_report(report: Array[Dictionary]) -> void:
	_last_state = []
	var lines := PackedStringArray()
	for f in report.size():
		var r := report[f]
		var touching: Array = r["touching"]
		var where := PackedStringArray()
		for j in 3:
			if touching[j]:
				where.append(["base", "middle", "tip"][j])
		var text := "touches (%s)" % ", ".join(where) if not where.is_empty() else "does not reach"
		if r["penetrating"]:
			text = "[color=red]goes through the object when open[/color]"
		lines.append("%s: %s" % [FINGER_LABELS[f], text])
	_set_status("Solved. " + " · ".join(lines), false)


func _show_distances() -> void:
	if not _point or not _is_valid_body():
		return
	var solver := make_solver(_hand_of(_point))
	var d := solver.get_distances(_get_surface(), _point.global_transform, _point.finger_poses)
	var parts := PackedStringArray()
	for i in d.size():
		var label: String = FINGER_LABELS[i] if i < 5 else "Palm"
		var mm := d[i] * 1000.0
		var text := "%s %.1f mm" % [label, mm]
		if d[i] >= GXDKGrabSurface.FAR:
			text = "%s far" % label
		elif mm < -0.5:
			text = "[color=red]%s %.1f mm[/color]" % [label, mm]
		parts.append(text)
	_report.text = "Gap to the object (negative = goes through):\n" + " · ".join(parts)


func _set_status(text: String, error: bool) -> void:
	if not _message:
		return
	_message.text = "[color=red]%s[/color]" % text if error else text
	if error:
		push_warning("GXDK Grab Pose: " + text)


func _is_valid_body() -> bool:
	return _body != null and is_instance_valid(_body) and _body.is_inside_tree()


func _is_inside_point(node: Node) -> bool:
	var n := node.get_parent()
	while n and n != _body:
		if n is GXDKGrabPoint:
			return true
		n = n.get_parent()
	return false


func _new_point(undo: EditorUndoRedoManager, hand: int) -> GXDKGrabPoint:
	var p := GXDKGrabPoint.new()
	var n := 1
	while _body.has_node("GrabPoint%d" % n):
		n += 1
	p.name = "GrabPoint%d" % n
	p.left_hand = hand != 1
	p.right_hand = hand != 0
	var root := EditorInterface.get_edited_scene_root()
	undo.add_do_method(_body, "add_child", p, true)
	undo.add_do_property(p, "owner", root)
	undo.add_do_reference(p)
	undo.add_undo_method(_body, "remove_child", p)
	return p


func _do_transform(undo: EditorUndoRedoManager, point: GXDKGrabPoint,
		global_xform: Transform3D) -> void:
	var parent := (point.get_parent() if point.is_inside_tree() else _body) as Node3D
	undo.add_do_property(point, "transform",
		parent.global_transform.affine_inverse() * global_xform)
	undo.add_undo_property(point, "transform", point.transform)


func _do_poses(undo: EditorUndoRedoManager, point: GXDKGrabPoint,
		poses: GXDKFingerPoses) -> void:
	undo.add_do_property(point, "finger_poses", poses)
	undo.add_undo_property(point, "finger_poses", point.finger_poses)


func _select(node: Node) -> void:
	if not is_instance_valid(node):
		return
	var selection := EditorInterface.get_selection()
	selection.clear()
	selection.add_node(node)
	edit(_body, node as GXDKGrabPoint)


static func _grab_points(body: Node) -> Array[GXDKGrabPoint]:
	var out: Array[GXDKGrabPoint] = []
	if body:
		for c in body.get_children():
			if c is GXDKGrabPoint:
				out.append(c)
	return out


static func _hand_of(point: GXDKGrabPoint) -> int:
	return 0 if point.left_hand else 1


static func _hand_text(point: GXDKGrabPoint) -> String:
	if point.left_hand and point.right_hand:
		return "both"
	return "left" if point.left_hand else ("right" if point.right_hand else "none")


func _add_poses_state(poses: GXDKFingerPoses, state: Array) -> void:
	if not poses:
		return
	for p: String in _gizmo.pose_properties():
		state.append(poses.get(p))
#endregion
