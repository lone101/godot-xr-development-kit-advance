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
## each one is what the game shows in one controller state, a slice of one of the profile's poses
## (the rig's [code]FINAL_POSES[/code]). Changes go to a [b]draft[/b]; each final pose has its
## own [b]Apply[/b], which moves it to the profile and saves it, and [b]Apply all[/b] does every
## one and leaves the edit mode. A profile without a file starts with a [b]proposal[/b] for this
## hand (the rig's [code]propose()[/code]); "Propose" makes it again. Each finger is edited with
## its sliders or with the handles in the viewport ([code]gxdk_finger_pose_gizmo.gd[/code]); the
## check flags fingers going into each other or into the palm. Nothing is saved in the scene
## while editing; every edit of the draft has undo and redo (applying saves files: it has
## none).[br]
## On an avatar model, its [b]Skin[/b] section computes the hand's skin weights again from the
## finger bones ([GXDKHandSkin]), previews them on the poses being edited and saves them as a
## file of the game that the profile uses; the imported model is never changed.[br]
## [code]plugin.gd[/code] creates it (patch P34). It has no [code]class_name[/code]: it only exists
## in the editor.


#region Constants
const GIZMO := "res://addons/gxdk_advance/editor/finger_pose/gxdk_finger_pose_gizmo.gd"
const VIEW := "res://addons/gxdk_advance/editor/finger_pose/gxdk_finger_pose_view.gd"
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
## The handles the gizmo shows ([member handle_detail]): the finger ones (tip, middle joint and
## the thumb's roll), also one per phalanx, and also the roll of each phalanx (avatar only).
const HANDLE_DETAIL_NAMES: Array[String] = ["Fingers", "Joints", "Joints and roll"]
## Margin (m) around the hands when the 3D view is centred on them ([method focus_view]).
const FOCUS_MARGIN := 0.04
## How far the 3D view is left from the hands, in diagonals of their box.
const FOCUS_DISTANCE := 1.6
#endregion


#region Public variables
## The gizmo with the handles in the viewport ([code]gxdk_finger_pose_gizmo.gd[/code]).
var gizmo: EditorNode3DGizmoPlugin:
	get:
		return _gizmo
## Which handles the gizmo shows in the viewport, an index of [constant HANDLE_DETAIL_NAMES]
## ([method set_handle_detail]).
var handle_detail: int:
	get:
		return _handle_detail
## The hand skin computed or loaded in this edit mode (null if none): what "Preview" shows.
var hand_skin: GXDKHandSkin:
	get:
		return _skin
## true while the model shows [member hand_skin] instead of what the game uses.
var skin_preview: bool:
	get:
		return _skin_preview
## Outside the edit mode: the avatar inside the selected node, to edit instead of it
## ([method edit_suggested]; fork issue #108), or null.
var suggested: GXDKPlayerAvatar:
	get:
		return _suggested if is_instance_valid(_suggested) else null
## Outside the edit mode: the selected avatar, which has a model for its mode but has not built
## it (its skeleton is missing), to build again ([method rebuild_avatar]; fork issue #107), or
## null.
var rebuild_target: GXDKPlayerAvatar:
	get:
		return _rebuild_target if is_instance_valid(_rebuild_target) else null
#endregion


#region Private variables
var _gizmo: EditorNode3DGizmoPlugin
var _handle_detail := 1
var _focusing := false                # the selection is the focus helper for a moment
var _skin: GXDKHandSkin
var _skin_preview := false
var _suggested: GXDKPlayerAvatar
var _rebuild_target: GXDKPlayerAvatar
var _rebuild_keep: GXDKHandProfile    # the draft to go on with once it is rebuilt
var _skin_box: Control
var _skin_label: Label
var _skin_check: CheckBox
var _skin_blend: EditorSpinSlider
var _skin_amount: EditorSpinSlider
var _title: Label
var _mode: Label
var _edit_button: Button
var _apply_button: Button
var _reset_button: Button
var _message: RichTextLabel
var _suggest_button: Button
var _rebuild_button: Button
var _content: Control
var _side_option: OptionButton
var _handle_option: OptionButton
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


## Chooses the handles the gizmo shows: an index of [constant HANDLE_DETAIL_NAMES].
func set_handle_detail(detail: int) -> void:
	_handle_detail = clampi(detail, 0, HANDLE_DETAIL_NAMES.size() - 1)
	_changed()
	_sync()


## Computes the hand skin of the edited avatar model again from its finger bones (see
## [GXDKHandSkin]: [param joint_blend] and [param amount] are its), keeps it in memory and
## previews it on the model. Null if the hand edited is not a model's (the GXDK hand has its own
## skin) or it has no hand vertices. Nothing is saved until [method save_skin].
func recompute_skin(joint_blend := 0.3, amount := 1.0) -> GXDKHandSkin:
	var skel := _skin_skeleton()
	if skel == null:
		_set_status("Only an avatar model's hands have a skin to compute again.", true)
		return null
	# Computed on the model's own weights, whatever it shows now.
	var computed := GXDKHandSkin.compute(_skin_model(), skel, _skin_bones(skel), joint_blend,
		amount)
	if computed.is_empty():
		_set_status("No hand vertices to weight again were found on this model.", true)
		return null
	_skin = computed
	set_skin_preview(true)
	_set_status(("Hand skin computed again: %d vertices (not saved yet). Look at it in each "
		+ "pose, then save it.") % computed.get_vertex_count(), false)
	return computed


## Shows on the model the computed hand skin ([param on]) or what the game uses (the applied
## profile's, or the model's own weights).
func set_skin_preview(on: bool) -> void:
	_skin_preview = on and _skin != null
	_show_skin()
	_sync()


## Saves the computed hand skin as [param path] (a file of the game, not in the kit's folder)
## and the profile uses it from then on (it is saved too, and given to the avatar). A profile
## without a file asks where to save it first. No undo, as when applying.
func save_skin(path: String) -> Error:
	if _skin == null or not _editing:
		return ERR_UNCONFIGURED
	if path.begins_with(KIT_FOLDER):
		_set_status("The kit's folder is not written: choose a folder of the game.", true)
		return ERR_FILE_NO_PERMISSION
	if _needs_file(func() -> void: save_skin(path)):
		return ERR_FILE_BAD_PATH
	var skin := _skin
	var err := ResourceSaver.save(skin, path)
	if err != OK:
		_set_status("The hand skin could not be saved (error %d)." % err, true)
		return err
	skin.take_over_path(path)
	_profile.hand_skin = skin
	err = _commit()
	if err == OK:
		_set_status("Hand skin saved as %s and used by the profile %s." % [path,
			_profile.resource_path], false)
	_skin_preview = false
	_show_skin()
	_sync()
	return err


## The profile stops using a hand skin (the model's own weights again); its file is not deleted.
func remove_skin() -> Error:
	if not _editing:
		return ERR_UNCONFIGURED
	_skin = null
	_skin_preview = false
	var err := OK
	if _profile != null and _profile.hand_skin != null:
		_profile.hand_skin = null
		if _has_file(_profile):
			err = _commit()
		_set_status("The profile uses the model's own skin weights again.", false)
	_show_skin()
	_sync()
	return err


## Sets finger [param finger] (0 thumb … 4 little) apart in the edited final pose, with the
## values it shows now, with undo: from then on only this controller state shows its values
## ([member GXDKHandProfile.state_poses]). Returns the draft's state pose that holds it (null if
## the finger is not inherited in a controller state, see [member finger_sources]).
func own_finger(finger: int) -> GXDKFingerPoses:
	var src: Dictionary = finger_sources[finger]
	if src.get("own", false):
		return src["edited"]
	if not src.get("inherited", false):
		return null
	_own(finger, {}, "GXDK: Own finger in " + final_pose["label"])
	return _draft.get_state_pose(src["state"])


## Finger [param finger] (0 thumb … 4 little), set apart in the edited final pose, inherits again
## the pose its closure is at, with undo.
func inherit_finger(finger: int) -> void:
	var src: Dictionary = finger_sources[finger]
	if not src.get("own", false):
		return
	var p: GXDKFingerPoses = src["edited"]
	var prop: String = GXDKFingerPoseSolver.ENABLED_PROPERTIES[finger]
	var undo := _plugin.get_undo_redo()
	undo.create_action("GXDK: Inherit finger in " + final_pose["label"], UndoRedo.MERGE_DISABLE,
		_draft)
	undo.add_do_property(p, prop, false)
	undo.add_undo_property(p, prop, true)
	undo.commit_action()
	_changed()
	_sync()


## Selects [member suggested] in the editor, which edits its hands.
func edit_suggested() -> void:
	var avatar := suggested
	if avatar == null:
		return
	var selection := EditorInterface.get_selection()
	selection.clear()
	selection.add_node(avatar)


## Builds [member rebuild_target]'s model again and, once built, edits its hands. Call it with
## [code]await[/code]; false if it still has no skeleton.
func rebuild_avatar() -> bool:
	var avatar := rebuild_target
	if avatar == null:
		return false
	avatar.rebuild()
	for i in 2:
		await get_tree().process_frame
	if not is_instance_valid(avatar) or avatar.get_skeleton() == null:
		_set_status("%s still has no model skeleton: look at its warnings in the Scene dock."
			% (avatar.name if is_instance_valid(avatar) else "The avatar"), true)
		_sync()
		return false
	if not _editing:
		_begin_session(avatar, _rebuild_keep)
	_sync()
	return _editing


## How far (m) from the centre of [param box] the 3D view is left by [method focus_view].
static func focus_distance(box: AABB) -> float:
	return maxf(box.size.length() * FOCUS_DISTANCE, 0.3)


## The box (global) around the hands shown, in the pose shown; without size outside the edit
## mode.
func get_hands_bounds() -> AABB:
	var box := AABB()
	var first := true
	if _rig == null or not _editing:
		return box
	var pv := preview
	for s in sides:
		var shown: Skeleton3D = _rig.get_skeleton(s)
		var shapes: Dictionary = _rig.shapes(s, _rig.evaluate(s, pv[0], pv[1]))
		if shown == null or shapes.is_empty():
			continue
		var points: Array[Vector3] = [(shapes["palm"] as Transform3D).origin]
		for ph: Array in shapes["phalanges"]:
			points.append(ph[0])
			points.append(ph[1])
		for p in points:
			var g := shown.global_transform * p
			box = AABB(g, Vector3.ZERO) if first else box.expand(g)
			first = false
	return box.grow(FOCUS_MARGIN) if not first else box


## Centres the editor's 3D view on the hands shown (the chosen side, or both): on an avatar with
## arms the model rests with its arms apart, so its hands are far from the controllers' and it is
## easy to look at the wrong ones. It uses the editor's own "Focus Selection" on a helper box
## around the hands, which is selected for a moment, and then brings the view to
## [method focus_distance]; the selection and the edit mode stay as they were. Call it with
## [code]await[/code]; false if there is no hand or the editor's entry is not found.
func focus_view() -> bool:
	var box := get_hands_bounds()
	var entries: Array = load(VIEW).focus_entries()
	if _focusing or not box.has_volume() or entries.is_empty():
		if not _focusing:
			_set_status("The 3D view could not be centred on the hand.", true)
		return false
	_focusing = true
	var helper := MeshInstance3D.new()
	helper.name = "GXDKFingerPoseFocus"
	var mesh := BoxMesh.new()
	mesh.size = box.size
	helper.mesh = mesh
	helper.transparency = 1.0
	helper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_target.add_child(helper, false, Node.INTERNAL_MODE_BACK)
	helper.global_transform = Transform3D(Basis(), box.get_center())
	var selection := EditorInterface.get_selection()
	var selected := selection.get_selected_nodes()
	selection.clear()
	selection.add_node(helper)
	# The editor takes the selection's size in its next frames.
	for i in 2:
		await get_tree().process_frame
	var center := box.get_center()
	for entry: Array in entries:
		(entry[0] as PopupMenu).id_pressed.emit(entry[1])
	selection.clear()
	for n in selected:
		if is_instance_valid(n):
			selection.add_node(n)
	helper.get_parent().remove_child(helper)
	helper.queue_free()
	# Until the editor has told the selection is back.
	for i in 2:
		await get_tree().process_frame
	_focusing = false
	if _editing and is_instance_valid(_target):
		_target.update_gizmos()
	for entry: Array in entries:
		await load(VIEW).zoom_view(get_tree(), entry[2], center, focus_distance(box))
	_set_status("3D view centred on %s." % ("both hands" if sides.size() > 1 else "the %s hand"
		% SIDE_NAMES[sides[0]].to_lower()), false)
	return true
#endregion


#region Private functions
# true if the edit mode does not start on [param node], with the reason in the status: an avatar
# that has a model for its mode but no skeleton (it is never shown with the GXDK hands instead),
# or a node with an avatar inside (that avatar is proposed).
func _stops_at(node: Node3D) -> bool:
	var avatar := node as GXDKPlayerAvatar
	if avatar:
		var scene: PackedScene = avatar.arms_scene if avatar.mode == GXDKPlayerAvatar.Mode.IK_ARMS \
			else (avatar.body_scene if avatar.mode == GXDKPlayerAvatar.Mode.FULL_BODY else null)
		if scene == null or avatar.get_skeleton() != null:
			return false
		_end_session()
		_rebuild_target = avatar
		_set_status(("%s has a model (%s) but has not built it, so there is no hand to edit "
			+ "(it happens when the kit's scripts reload): rebuild it.") % [avatar.name,
			scene.resource_path.get_file()], true)
		return true
	if node is GXDKAvatarCollisionHand or node is Skeleton3D:
		return false
	var inner := _find_avatar(node)
	if inner == null:
		return false
	_end_session()
	_suggested = inner
	_set_status("%s holds the avatar %s: edit its hands instead." % [node.name,
		_suggested.name], true)
	return true


# The first GXDKPlayerAvatar below [param n] (not [param n] itself), or null.
static func _find_avatar(n: Node) -> GXDKPlayerAvatar:
	for c in n.get_children():
		if c is GXDKPlayerAvatar:
			return c
		var a := _find_avatar(c)
		if a:
			return a
	return null


func _begin_session(node: Node3D, keep: GXDKHandProfile = null) -> void:
	_suggested = null
	_rebuild_target = null
	_rebuild_keep = keep
	if _stops_at(node):
		return
	var kept := _skin if keep != null else null
	var previewed := _skin_preview and keep != null
	super(node, keep)
	_skin = kept if kept != null else (_profile.hand_skin if _profile else null)
	_skin_preview = previewed and _skin != null and _editing
	if _editing and _skin_preview:
		_show_skin()


func _end_session() -> void:
	if _editing and _skin_preview:
		_skin_preview = false
		_show_skin()
	super()


# The skeleton of the avatar model whose hands are edited (null on the GXDK hand).
func _skin_skeleton() -> Skeleton3D:
	if not _editing or _rig == null or _rig.kind != _rig.AVATAR or not _rig.is_valid():
		return null
	return _rig.get_skeleton(_rig.get_sides()[0])


# The node that holds the meshes of the model edited.
func _skin_model() -> Node:
	var avatar := _target as GXDKPlayerAvatar
	return avatar.get_model() if avatar else _target


func _skin_bones(skel: Skeleton3D) -> Dictionary:
	var avatar := _target as GXDKPlayerAvatar
	return avatar.get_bones() if avatar else GXDKBoneProfile.detect(skel)


# The model shows the computed hand skin (while previewing) or what the game uses: the hand skin
# of the profile its avatar has, or its own weights.
func _show_skin() -> void:
	var skel := _skin_skeleton()
	var model := _skin_model() if skel else null
	if model == null or not is_instance_valid(model):
		return
	GXDKHandSkin.remove(model)
	var shown := _skin
	if not _skin_preview:
		var used: GXDKHandProfile = _profile_owner.get(_profile_property) \
			if _profile_owner != null and is_instance_valid(_profile_owner) else null
		shown = used.hand_skin if used else null
	if shown != null:
		shown.apply(skel)


func _process(delta: float) -> void:
	if not _editing and rebuild_target != null and rebuild_target.get_skeleton() != null:
		# The avatar built its model again by itself (after a script reload): edit it, keeping
		# the draft.
		_begin_session(rebuild_target, _rebuild_keep)
		_sync()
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
	# The preview (closures, held, sides) is worked out again only after a change (fork issue
	# #90); the modifiers keep posing the hands with the last one.
	var pv: Array = []
	for m: Node in _modifiers:
		if m.get("revision") == _revision:
			continue
		if pv.is_empty():
			pv = preview
		m.set("closures", pv[0])
		m.set("held", pv[1])
		m.set("sides", sides)
		m.set("revision", _revision)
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
	if not is_visible_in_tree() or _focusing:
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
	row = HBoxContainer.new()
	box.add_child(row)
	_suggest_button = _button(row, "Edit", "Select the avatar inside the selected node and edit "
		+ "its hands", edit_suggested)
	_rebuild_button = _button(row, "Rebuild model", "Build the avatar's model again and edit its "
		+ "hands", func() -> void: rebuild_avatar())
	_content = VBoxContainer.new()
	box.add_child(_content)

	row = _row(_content, "Hand")
	_side_option = OptionButton.new()
	for n in SIDE_NAMES:
		_side_option.add_item(n)
	_side_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_side_option.item_selected.connect(set_side)
	row.add_child(_side_option)
	_button(row, "Focus view", "Centre the 3D view on the hand shown (or on both): on an "
		+ "avatar the model's hands are not where the controllers' hands are", func() -> void:
			focus_view())
	row = _row(_content, "Handles")
	_handle_option = OptionButton.new()
	for n in HANDLE_DETAIL_NAMES:
		_handle_option.add_item(n)
	_handle_option.tooltip_text = ("Handles in the 3D view. Fingers: the tip (close / open), "
		+ "the middle joint (spread) and the thumb's roll. Joints: also one in the middle of "
		+ "each phalanx, which turns it about its joint. Joints and roll: also one beside each "
		+ "phalanx for its roll (avatar only).")
	_handle_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_handle_option.item_selected.connect(set_handle_detail)
	row.add_child(_handle_option)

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

	_skin_box = VBoxContainer.new()
	_content.add_child(_skin_box)
	_section(_skin_box, "Skin (the hand mesh's weights, from the finger bones)")
	_skin_label = Label.new()
	_skin_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_skin_label.add_theme_color_override("font_color",
		get_theme_color("font_disabled_color", "Editor"))
	_skin_box.add_child(_skin_label)
	_skin_blend = _slider(_skin_box, "Joint blend", 0.05, 0.5, 0.3, "")
	_skin_blend.step = 0.01
	_skin_blend.tooltip_text = ("How much of each phalanx, from the joint, shares its weights "
		+ "with the next bone: low folds sharply, high bends the whole phalanx.")
	_skin_amount = _slider(_skin_box, "Amount", 0.0, 1.0, 1.0, "")
	_skin_amount.step = 0.01
	_skin_amount.tooltip_text = "0: the model's own weights; 1: only the computed ones."
	row = HBoxContainer.new()
	_skin_box.add_child(row)
	_button(row, "Recompute", "Compute the hand's skin weights again from its finger bones and "
		+ "preview them (nothing is saved)", func() -> void:
			recompute_skin(_skin_blend.value, _skin_amount.value))
	_skin_check = CheckBox.new()
	_skin_check.text = "Preview"
	_skin_check.tooltip_text = "Show the computed skin (on) or what the game uses now (off)"
	_skin_check.toggled.connect(func(on: bool) -> void:
		if not _syncing:
			set_skin_preview(on))
	row.add_child(_skin_check)
	row = HBoxContainer.new()
	_skin_box.add_child(row)
	_button(row, "Save as…", "Save the computed skin as a file of the game; the profile uses "
		+ "it from then on", func() -> void:
			_ask_path(true, "Save the hand skin", func(p: String) -> void: save_skin(p)))
	_button(row, "Remove", "The profile stops using a hand skin: the model's own weights",
		func() -> void: remove_skin())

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
	var row := HBoxContainer.new()
	_content.add_child(row)
	var l := Label.new()
	l.text = FINGER_LABELS[f]
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_color_override("font_color", get_theme_color("accent_color", "Editor"))
	row.add_child(l)
	var inherit := _button(row, "Inherit", "This finger takes again, in this pose, the pose its "
		+ "closure is at (as before it was edited here)", func() -> void: inherit_finger(f))
	var labels: Array = PARAM_LABELS[0 if f == 0 else 1]
	var controls := {"label": l, "row": row, "inherit": inherit, "params": [], "roll": [],
		"names": labels}
	var props := _param_properties(f)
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
	_suggest_button.visible = suggested != null
	if suggested:
		_suggest_button.text = "Edit %s" % suggested.name
	_rebuild_button.visible = rebuild_target != null
	_apply_button.disabled = not _editing
	_reset_button.disabled = not _editing
	_content.visible = _editing
	if _editing:
		_side_option.selected = _side
		_side_option.disabled = _rig.get_sides().size() < 2
		_handle_option.selected = _handle_detail
		var path := _profile.resource_path if _has_file(_profile) else ""
		_profile_label.text = "Profile: %s%s" % [path if path != "" else "(not saved yet)",
			_owner_text(" · used by ")]
		_sync_final_list()
		_sync_skin()
		_state_option.selected = _state if _free else -1
		_closure_slider.set_value_no_signal(_closure)
		_held_slider.set_value_no_signal(_held)
		_sync_fingers()
	_syncing = false


func _sync_skin() -> void:
	_skin_box.visible = _rig != null and _rig.kind == _rig.AVATAR
	if not _skin_box.visible:
		return
	var used := _profile.hand_skin if _profile else null
	var text := "The model's own weights."
	if _skin != null and _skin != used:
		text = "Computed, not saved: %d vertices." % _skin.get_vertex_count()
	elif used != null:
		text = "The profile uses %s (%d vertices)." % [used.resource_path
			if used.resource_path != "" else "a skin without a file", used.get_vertex_count()]
	_skin_label.text = text
	_skin_check.set_pressed_no_signal(_skin_preview)
	_skin_check.disabled = _skin == null
	if _skin != null:
		_skin_blend.set_value_no_signal(_skin.joint_blend)
		_skin_amount.set_value_no_signal(_skin.amount)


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
		# A finger not of this final pose shows its source (finger_sources), also on each slider.
		var src: Dictionary = sources[f]
		var shown := not src.is_empty()
		var finger_pose: GXDKFingerPoses = src["edited"] if shown else edited
		var props := _param_properties(f)
		var l := controls["label"] as Label
		(controls["row"] as Control).visible = shown
		(controls["inherit"] as Control).visible = src.get("own", false)
		l.text = FINGER_LABELS[f]
		l.tooltip_text = ""
		var share := (" (%d%% of it)" % roundi(src["weight"] * 100.0)) \
			if shown and src["weight"] < 0.995 else ""
		var tag := ""  # The source next to each slider too (fork issue #110).
		if src.get("own", false):
			l.text += "  · its own in this pose"
			tag = "  · this pose"
		elif src.get("inherited", false):
			l.text += "  · inherited from \"%s\"%s" % [src["final"]["label"], share]
			l.tooltip_text = "Edit it to give it its own value in this pose only."
			tag = "  ← inherited from %s" % src["final"]["label"]
		elif shown and src["final"]["name"] != final_pose["name"]:
			l.text += "  · from \"%s\"%s, applied with it" % [src["final"]["label"], share]
			tag = "  ← edits %s" % src["final"]["label"]
		for i in props.size():
			var slider := controls["params"][i] as EditorSpinSlider
			slider.label = controls["names"][i] + tag
			slider.tooltip_text = l.tooltip_text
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
