#-------------------------------------------------------------------------------
# gxdk_finger_pose_dock.gd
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
extends "res://addons/gxdk_advance/editor/finger_pose/gxdk_finger_pose_session.gd"

## The editor's "GXDK Finger Poses" dock: the controller finger poses of a hand model, seen and
## edited on the model itself.
##
## Opening its tab with a node selected enters the [b]edit mode[/b] on the hand that node shows:
## a [GXDKPlayerAvatar] (its arms or body model), a node with a humanoid skeleton (an imported
## model), a skeleton with the GXDK hand's bones, or any other [Node3D] (the dock puts the GXDK
## hands there, only while editing). The fingers are posed every frame with the game's own code
## ([code]gxdk_finger_pose_rig.gd[/code]): [GXDKControllerFingersModifier3D] blends the four
## poses of a [GXDKHandProfile] and, on an avatar, [GXDKArmsModifier3D] copies them onto the
## model with the profile's copy from rest and roll.[br]
## The dock edits [b]final poses[/b] (hand at rest, fist, index on the trigger, trigger pressed,
## fingers on the grip, grip pressed, thumb at rest, thumb on the buttons, holding, thumb up):
## each one is
## what the game shows in one controller state, and is a slice of one of the profile's poses
## (the rig's [code]FINAL_POSES[/code]). Changes go to a [b]draft[/b]; each final pose has its
## own [b]Apply[/b], which moves it to the profile and saves it, and [b]Apply all[/b] does every
## one and leaves the edit mode. A profile without a file starts with a [b]proposal[/b] for this
## hand (the rig's [code]propose()[/code]); "Propose" makes it again. Each finger is edited with
## its sliders or with the handles in the viewport ([code]gxdk_finger_pose_gizmo.gd[/code]); the
## check flags fingers going into each other or into the palm. Nothing is saved in the scene
## while editing; every edit of the draft has undo and redo (applying saves files: it has
## none).[br]
## [code]plugin.gd[/code] creates it (patch P34). It has no [code]class_name[/code]: it only exists
## in the editor.


#region Constants
const GIZMO := "res://addons/gxdk_advance/editor/finger_pose/gxdk_finger_pose_gizmo.gd"
## Name of each finger slider: spread and the three curls, and the thumb's twist (thumb, other
## fingers).
const PARAM_LABELS: Array = [
	["Flex (spread)", "Towards fingers", "Base", "Tip", "Twist (opposition)"],
	["Spread", "Base", "Middle", "Tip"],
]
const ROLL_LABELS: Array = [
	["Roll metacarpal", "Roll base", "Roll tip"],
	["Roll base", "Roll middle", "Roll tip"],
]
#endregion


#region Public variables
## The gizmo with the handles in the viewport ([code]gxdk_finger_pose_gizmo.gd[/code]).
var gizmo: EditorNode3DGizmoPlugin:
	get:
		return _gizmo
#endregion


#region Private variables
var _gizmo: EditorNode3DGizmoPlugin
var _title: Label
var _mode: Label
var _edit_button: Button
var _apply_button: Button
var _reset_button: Button
var _message: RichTextLabel
var _content: Control
var _side_option: OptionButton
var _profile_label: Label
var _final_list: ItemList
var _final_label: RichTextLabel
var _apply_pose_button: Button
var _state_option: OptionButton
var _closure_slider: EditorSpinSlider
var _held_slider: EditorSpinSlider
# Per finger: {"label", "params" (spread and the three curls; the thumb, also its twist), "roll"
# (three), "rest" (copy from rest)}.
var _finger_controls: Array = []
var _report: RichTextLabel
#endregion


#region Public functions
## Sets up the dock in the editor: adds it as a dock, registers its gizmo and listens to the
## selection.
func setup(plugin: EditorPlugin) -> void:
	_plugin = plugin
	name = "GXDK Finger Poses"
	_build()
	plugin.add_control_to_dock(EditorPlugin.DOCK_SLOT_RIGHT_UL, self)
	_gizmo = load(GIZMO).new(self)
	plugin.add_node_3d_gizmo_plugin(_gizmo)
	EditorInterface.get_selection().selection_changed.connect(_on_selection_changed)
	plugin.get_undo_redo().version_changed.connect(_on_history_changed)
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
		if undo.version_changed.is_connected(_on_history_changed):
			undo.version_changed.disconnect(_on_history_changed)
		if _plugin.scene_changed.is_connected(_on_scene_changed):
			_plugin.scene_changed.disconnect(_on_scene_changed)
		if _gizmo:
			_plugin.remove_node_3d_gizmo_plugin(_gizmo)
		_plugin.remove_control_from_docks(self)
	_gizmo = null
	queue_free()

#endregion


#region Private functions
func _process(delta: float) -> void:
	if not _editing:
		return
	if _rig == null or not _rig.is_valid() or not is_instance_valid(_target):
		# The avatar rebuilt its model (or it went away): start again on the same node, keeping
		# the draft.
		var node := _target if is_instance_valid(_target) else null
		var kept := _draft
		_end_session()
		if node:
			_begin_session(node, kept)
		_sync()
		return
	var pv := preview
	for m: Node in _modifiers:
		m.set("closures", pv[0])
		m.set("held", pv[1])
		m.set("sides", sides)
	if _dirty:
		_check_timer += delta
		if _check_timer >= CHECK_TIME:
			_dirty = false
			check_now()
			_sync_final_list()
			_target.update_gizmos()


func _on_history_changed() -> void:
	_changed()
	_sync()


func _on_selection_changed() -> void:
	if not is_visible_in_tree():
		return
	var nodes := EditorInterface.get_selection().get_selected_nodes()
	var node: Node = nodes[0] if nodes.size() == 1 else null
	# A part of what is edited (a mesh of the model) counts as it.
	if _editing and node and is_instance_valid(_target) and _target.is_ancestor_of(node):
		node = _target
	if _editing and node == _target:
		return
	if node != _closed_target:
		_closed_target = null
	_end_session()
	if node is Node3D and node != _closed_target:
		_begin_session(node)
	_sync()


func _on_scene_changed(_root: Node) -> void:
	_end_session()
	_closed_target = null
	_on_selection_changed()
	_sync()


func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		_closed_target = null
		_end_session()
		_sync()
		return
	_on_selection_changed()


# Enters the edit mode again after apply() (the "Edit" button).
func _start_editing() -> void:
	_closed_target = null
	_on_selection_changed()


func _set_status(text: String, error: bool) -> void:
	if not _message:
		return
	_message.text = ("[color=orange]%s[/color]" if error else "%s") % text


func _on_checked() -> void:
	if _report:
		_report.text = _report_bbcode


func _build() -> void:
	custom_minimum_size = Vector2(280, 0)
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
	_apply_button = _button(row, "Apply all", "Apply every pose, save the profile and leave the "
		+ "edit mode", func() -> void: apply())
	_reset_button = _button(row, "Reset", "Drop every change that is not applied", reset)
	_button(row, "Propose", "Make a proposal for every pose of this hand again", func() -> void:
		propose())
	_message = _rich_text(box)
	_content = VBoxContainer.new()
	box.add_child(_content)

	row = _row(_content, "Hand")
	_side_option = OptionButton.new()
	for n in SIDE_NAMES:
		_side_option.add_item(n)
	_side_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_side_option.item_selected.connect(set_side)
	row.add_child(_side_option)

	_section(_content, "Profile (the poses, roll and copy of this hand model)")
	_profile_label = Label.new()
	_profile_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_profile_label.add_theme_color_override("font_color",
		get_theme_color("font_disabled_color", "Editor"))
	_content.add_child(_profile_label)
	row = HBoxContainer.new()
	_content.add_child(row)
	_button(row, "New", "A new profile, starting from a proposal", new_profile)
	_button(row, "Load…", "Edit a GXDKHandProfile file", func() -> void:
		_ask_path(false, "Load a hand profile", func(p: String) -> void: load_profile(p)))
	_button(row, "Save as…", "Save the applied profile as a new file", func() -> void:
		_ask_path(true, "Save the hand profile", func(p: String) -> void: save_profile(p)))

	_section(_content, "Final poses (• = changed, not applied)")
	_final_list = ItemList.new()
	_final_list.auto_height = true
	_final_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for fp: Dictionary in load(RIG).FINAL_POSES:
		_final_list.add_item(fp["label"])
	_final_list.item_selected.connect(func(i: int) -> void:
		select_final_pose(load(RIG).FINAL_POSES[i]["name"]))
	_content.add_child(_final_list)
	_final_label = _rich_text(_content)
	row = HBoxContainer.new()
	_content.add_child(row)
	_apply_pose_button = _button(row, "Apply pose", "Apply this pose: move it from the draft "
		+ "to the profile and save it", func() -> void: apply_pose())
	_button(row, "Revert", "Drop this pose's changes that are not applied", revert_pose)
	_button(row, "Kit's", "This pose with the kit's values", kit_pose)
	row = HBoxContainer.new()
	_content.add_child(row)
	_button(row, "Load…", "Take the values of a GXDKFingerPoses file", func() -> void:
		_ask_path(false, "Load a finger pose", func(p: String) -> void: load_pose(p)))
	_button(row, "Save as…", "Save the pose that holds this one as a file of its own",
		func() -> void:
			_ask_path(true, "Save the finger pose", func(p: String) -> void: save_pose(p)))

	_section(_content, "Fingers of this pose (degrees; also with the handles)")
	for f in 5:
		_build_finger(f)

	_section(_content, "Free preview (the game's blend)")
	_state_option = OptionButton.new()
	for st: Array in STATES:
		_state_option.add_item(st[0])
	_state_option.item_selected.connect(set_state)
	_content.add_child(_state_option)
	_closure_slider = _slider(_content, "Closure", 0.0, 1.0, 0.0, "")
	_closure_slider.step = 0.01
	_closure_slider.value_changed.connect(func(v: float) -> void:
		if not _syncing:
			set_closure(v))
	_held_slider = _slider(_content, "Holding", 0.0, 1.0, 0.0, "")
	_held_slider.step = 0.01
	_held_slider.value_changed.connect(func(v: float) -> void:
		if not _syncing:
			set_held(v))

	_section(_content, "Check (fingers into each other or into the palm)")
	_button(_content, "Check now", "Check this pose, the fist and holding", func() -> void:
		check_now())
	_report = _rich_text(_content)


func _build_finger(f: int) -> void:
	var l := Label.new()
	l.text = FINGER_LABELS[f]
	l.add_theme_color_override("font_color", get_theme_color("accent_color", "Editor"))
	_content.add_child(l)
	var controls := {"label": l, "params": [], "roll": []}
	var props := _param_properties(f)
	var labels: Array = PARAM_LABELS[0 if f == 0 else 1]
	for i in props.size():
		var limits: Vector2 = PARAM_RANGES[i] if i < 4 else TWIST_RANGE
		var s := _slider(_content, labels[i], limits.x, limits.y, 0, "°")
		var prop: String = props[i]
		s.value_changed.connect(func(v: float) -> void:
			if not _syncing:
				set_pose_value(prop, deg_to_rad(v)))
		controls["params"].append(s)
	var roll_labels: Array = ROLL_LABELS[0 if f == 0 else 1]
	for k in 3:
		var s := _slider(_content, roll_labels[k], ROLL_RANGE.x, ROLL_RANGE.y, 0, "°")
		s.value_changed.connect(func(v: float) -> void:
			if not _syncing:
				set_roll(f, k, deg_to_rad(v)))
		controls["roll"].append(s)
	var rest := _slider(_content, "Copy from rest" if f == 0 else "Copy from rest (all 4)",
		0.0, 1.0, 0.0, "")
	rest.step = 0.01
	rest.tooltip_text = ("0: the phalanges point where the GXDK ones point; 1: they turn from "
		+ "this model's rest as the GXDK ones turn from theirs. For fingers that rest far from "
		+ "the GXDK hand's (a thumb that hooks).")
	rest.value_changed.connect(func(v: float) -> void:
		if not _syncing:
			set_pose_value(GXDKHandProfile.REST_RELATIVE_PROPERTIES[f], v))
	controls["rest"] = rest
	_finger_controls.append(controls)


# The pose properties of finger [param f]'s sliders: spread, the three curls and, on the thumb,
# its twist.
static func _param_properties(f: int) -> Array[String]:
	var props: Array[String] = [GXDKFingerPoseSolver.SPREAD_PROPERTIES[f]]
	props.append_array(GXDKFingerPoseSolver.CURL_PROPERTIES[f])
	if f == 0:
		props.append("thumb_metacarpal_twist")
	return props


func _sync() -> void:
	if not _title:
		return
	_syncing = true
	_title.text = "Fingers of %s" % _target.name if _editing and is_instance_valid(_target) \
		else "GXDK Finger Poses"
	if _editing:
		_mode.text = ("EDIT MODE · %s. Edit each final pose and apply it; the fingers move with "
			+ "the game's own code.") % ("avatar model" if _rig.kind == _rig.AVATAR
			else "GXDK hand")
	else:
		_mode.text = "Select a GXDKPlayerAvatar, a hand model or any 3D node (for the GXDK " \
			+ "hands) with this tab open."
	_edit_button.visible = not _editing and _closed_target != null \
		and is_instance_valid(_closed_target)
	_apply_button.disabled = not _editing
	_reset_button.disabled = not _editing
	_content.visible = _editing
	if _editing:
		_side_option.selected = _side
		_side_option.disabled = _rig.get_sides().size() < 2
		var path := _profile.resource_path if _has_file(_profile) else ""
		_profile_label.text = "Profile: %s%s" % [path if path != "" else "(not saved yet)",
			_owner_text(" · used by ")]
		_sync_final_list()
		_state_option.selected = _state if _free else -1
		_closure_slider.set_value_no_signal(_closure)
		_held_slider.set_value_no_signal(_held)
		_sync_fingers()
	_syncing = false


func _sync_final_list() -> void:
	if _final_list == null or not _editing:
		return
	var finals: Array = load(RIG).FINAL_POSES
	var changed := unapplied
	for i in finals.size():
		var fp: Dictionary = finals[i]
		_final_list.set_item_text(i, fp["label"] + ("  •" if fp["name"] in changed else ""))
		if fp["name"] == _final:
			_final_list.select(i)
	var fp := final_pose
	var shared: Array[String] = []
	for other: Dictionary in finals:
		if other["name"] != fp["name"] and other["pose"] == fp["pose"]:
			for f: int in other["fingers"]:
				if f in fp["fingers"] and not other["label"] in shared:
					shared.append(other["label"])
	_final_label.text = "[i]%s pose, %s.[/i]%s%s" % [fp["pose"].capitalize(), ", ".join(
		(fp["fingers"] as Array).map(func(f: int) -> String: return FINGER_LABELS[f].to_lower())),
		(" Shares fingers with: " + ", ".join(shared) + ".") if not shared.is_empty() else "",
		" [color=orange]Not applied.[/color]" if fp["name"] in changed else ""]
	var thumb_up_off: bool = fp["pose"] == "thumb_up" \
		and (_profile == null or _profile.thumb_up_pose == null)
	if thumb_up_off:
		_final_label.text += " [color=orange]Off in game until it is applied.[/color]"
	_apply_pose_button.disabled = not fp["name"] in changed and _has_file(_profile) \
		and not thumb_up_off


func _sync_fingers() -> void:
	var edited := pose
	if edited == null:
		return
	var was := _syncing
	_syncing = true
	var avatar: bool = _rig != null and _rig.kind == _rig.AVATAR
	var sources := finger_sources
	for f in 5:
		var controls: Dictionary = _finger_controls[f]
		# Every finger is editable in every final pose: one that is not of this final pose edits
		# the pose it shows here (finger_sources).
		var src: Dictionary = sources[f]
		var shown := not src.is_empty()
		var finger_pose: GXDKFingerPoses = src["edited"] if shown else edited
		var props := _param_properties(f)
		var l := controls["label"] as Label
		l.visible = shown
		l.text = FINGER_LABELS[f]
		if shown and src["final"]["name"] != final_pose["name"]:
			l.text += "  · from \"%s\"%s, applied with it" % [src["final"]["label"],
				(" (%d%% of it)" % roundi(src["weight"] * 100.0)) if src["weight"] < 0.995 else ""]
		for i in props.size():
			var slider := controls["params"][i] as EditorSpinSlider
			slider.set_value_no_signal(rad_to_deg(finger_pose.get(props[i])))
			slider.visible = shown
		var roll: Vector3 = _draft.get(GXDKHandProfile.ROLL_PROPERTIES[f])
		for k in 3:
			var slider := controls["roll"][k] as EditorSpinSlider
			slider.set_value_no_signal(rad_to_deg(roll[k]))
			slider.visible = shown and avatar
		var rest := controls["rest"] as EditorSpinSlider
		rest.set_value_no_signal(_draft.get_rest_relative(f))
		rest.visible = shown and avatar
	_syncing = was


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
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
	s.step = 0.5
	s.suffix = suffix
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(s)
	return s
#endregion
