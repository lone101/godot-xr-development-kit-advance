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

# Test of the "GXDK Finger Poses" dock inside the headless editor. It sets up a scene with a
# GXDKPlayerAvatar (IK arms, the sample mannequin) and an empty node, uses the dock as the user
# would and checks the result: the edit mode on the avatar's model, the first proposal, the final
# poses and their preview, a slider and a handle drag with undo, the thumb's twist and copy from
# rest, the per-pose Apply (the profile saved and given to the avatar), "Thumb up" off until it is
# applied, Reset, the check, the GXDK hands on an empty node and that nothing of the preview is
# saved in the scene. With a window and GXDK_CAPTURE=<folder> it also
# saves the pictures of the user manual. It prints OK or FAIL and closes the editor.

const SCENE := "res://finger_pose_test.tscn"
const PROFILE := "res://finger_pose_test_profile.tres"
const ARMS_MODEL := "res://tests/models/gxdk_test_mannequin_arms.glb"

var _fails: Array[String] = []


func _enter_tree() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _check(ok: bool, what: String) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		_fails.append(what)


func _run() -> void:
	await _frames(10)
	var root := Node3D.new()
	root.name = "FingerPoseTest"
	var avatar := GXDKPlayerAvatar.new()
	avatar.name = "Avatar"
	avatar.arms_scene = load(ARMS_MODEL)
	avatar.mode = GXDKPlayerAvatar.Mode.IK_ARMS
	root.add_child(avatar)
	avatar.owner = root
	var spot := Node3D.new()
	spot.name = "Spot"
	spot.position = Vector3(1.0, 1.0, 0.0)
	root.add_child(spot)
	spot.owner = root
	var ps := PackedScene.new()
	ps.pack(root)
	ResourceSaver.save(ps, SCENE)
	root.free()
	if FileAccess.file_exists(PROFILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PROFILE))
	EditorInterface.open_scene_from_path(SCENE)
	await _frames(10)
	var scene := EditorInterface.get_edited_scene_root()
	var dock = EditorInterface.get_base_control().find_child("GXDK Finger Poses", true, false)
	_check(dock != null, "the 'GXDK Finger Poses' dock is in the editor")
	_check(scene != null and scene.name == "FingerPoseTest", "scene open")
	if dock == null or scene == null:
		_finish()
		return
	avatar = scene.get_node("Avatar") as GXDKPlayerAvatar
	_check(avatar.get_skeleton() != null, "the avatar shows its model in the editor")
	var sel := EditorInterface.get_selection()
	_other_tab(dock)
	await _frames(2)
	sel.clear()
	sel.add_node(avatar)
	await _frames(3)
	_check(not dock.editing, "with another tab in front the dock does not edit")
	_tab_front(dock)
	await _frames(3)
	_check(dock.editing and dock.target == avatar,
		"opening the tab with the avatar enters the edit mode on it")
	var rig = dock.rig
	if rig == null:
		_finish()
		return
	_check(rig.kind == rig.AVATAR and rig.get_sides() == ([0, 1] as Array[int]),
		"an avatar rig with both hands")
	var skel := avatar.get_skeleton()
	var internal := skel.get_children(true).filter(func(n: Node) -> bool:
		return n.name.begins_with("GXDKFingerPosePreview"))
	_check(internal.size() == 1 and internal[0].get_parent() == skel and internal[0].owner == null,
		"one preview modifier on the model's skeleton, without an owner")
	_check(dock.profile == null and dock.draft != null,
		"without a profile, a draft to edit")
	print("  proposal: ", dock.proposal_notes, " unapplied: ", dock.unapplied)
	if _capturing():
		await _capture_hands(dock, avatar, OS.get_environment("GXDK_CAPTURE"))

	# Final poses and their preview.
	dock.select_final_pose("trigger_touch")
	var pv: Array = dock.preview
	_check(is_equal_approx(pv[0]["index"], 0.5) and is_equal_approx(pv[0]["middle"], 0.0),
		"'Index on the trigger' shows the index at 0.5 and the rest open")
	dock.select_final_pose("thumb_buttons")
	pv = dock.preview
	_check(is_equal_approx(pv[0]["thumb"], 0.5) and is_equal_approx(pv[0]["index"], 0.0),
		"'Thumb on the buttons' shows the thumb at 0.5")
	dock.select_final_pose("holding")
	_check(is_equal_approx(dock.preview[1], 1.0), "'Holding' shows the grab pose")
	dock.set_closure(0.3)
	_check(is_equal_approx(dock.preview[0]["ring"], 0.3), "the closure slider scrubs")

	# A slider of the index on the trigger, with undo.
	dock.select_final_pose("trigger_touch")
	var undo := get_undo_redo()
	var draft: GXDKHandProfile = dock.draft
	var first_unapplied: Array[String] = dock.unapplied
	var before: float = draft.controller_pose.index_distal_curl
	dock.set_pose_value("index_distal_curl", deg_to_rad(20.0))
	_check(is_equal_approx(draft.controller_pose.index_distal_curl, deg_to_rad(20.0)),
		"the slider changes the draft")
	var now_unapplied: Array[String] = dock.unapplied
	_check("trigger_touch" in now_unapplied and now_unapplied.filter(func(n: String) -> bool:
		return not n in first_unapplied and n != "trigger_touch").is_empty(),
		"the slider leaves 'Index on the trigger' (and no other) not applied")
	var history := undo.get_history_undo_redo(undo.get_object_history_id(draft.controller_pose))
	history.undo()
	_check(is_equal_approx(draft.controller_pose.index_distal_curl, before), "undo")
	history.redo()

	# Every finger is editable in every final pose: one that is not of it edits the pose it shows
	# there (the middle on "Index on the trigger" is the hand at rest's).
	var missing: Array[String] = []
	for fp: Dictionary in load(
			"res://addons/gxdk_advance/editor/finger_pose/gxdk_finger_pose_rig.gd").FINAL_POSES:
		dock.select_final_pose(fp["name"])
		for f in 5:
			if (dock.finger_sources[f] as Dictionary).is_empty():
				missing.append("%s/%d" % [fp["name"], f])
	_check(missing.is_empty(), "every finger has a pose to edit in every final pose %s" % [
		missing])
	dock.select_final_pose("trigger_touch")
	var src: Dictionary = dock.finger_sources[2]
	var middle_label := dock._finger_controls[2]["label"] as Label
	_check(src.get("pose") == "relaxed" and src["final"]["name"] == "rest"
		and dock.finger_sources[1]["final"]["name"] == "trigger_touch" and middle_label.visible
		and middle_label.text.contains("Hand at rest"),
		"on 'Index on the trigger' the middle is shown, from 'Hand at rest'")
	var relaxed: GXDKFingerPoses = draft.get_pose("relaxed")
	var middle_before: float = relaxed.middle_proximal_curl
	var controller_middle: float = draft.controller_pose.middle_proximal_curl
	dock.set_pose_value("middle_proximal_curl", deg_to_rad(40.0))
	_check(is_equal_approx(relaxed.middle_proximal_curl, deg_to_rad(40.0))
		and is_equal_approx(draft.controller_pose.middle_proximal_curl, controller_middle)
		and "rest" in dock.unapplied and src["edited"] == relaxed,
		"its slider edits the hand at rest's middle")
	undo.get_history_undo_redo(undo.get_object_history_id(relaxed)).undo()
	_check(is_equal_approx(relaxed.middle_proximal_curl, middle_before), "borrowed finger: undo")

	# Handles: on both sides, for every finger, and dragging the index's tip closes it.
	var handles: Dictionary = dock.gizmo.get_handles()
	_check(handles.has(1) and handles.has(11) and handles.has(101) and handles.has(111)
		and handles.has(102) and handles.has(4), "handles on both sides, for every finger")
	var cam := Camera3D.new()
	EditorInterface.get_base_control().add_child(cam)
	var tip: Vector3 = avatar.global_transform * (handles[101] as Vector3)
	cam.look_at_from_position(tip + Vector3(0.0, 0.05, 0.4), tip)
	var curl_before: float = draft.controller_pose.index_proximal_curl
	# Where the tip goes with the finger 25 degrees more closed.
	var pose := draft.controller_pose
	var saved := [pose.index_proximal_curl, pose.index_intermediate_curl, pose.index_distal_curl]
	for p in ["index_proximal_curl", "index_intermediate_curl", "index_distal_curl"]:
		pose.set(p, pose.get(p) + deg_to_rad(25.0))
	var goal: Vector3 = avatar.global_transform * (dock.gizmo.get_handles()[101] as Vector3)
	pose.index_proximal_curl = saved[0]
	pose.index_intermediate_curl = saved[1]
	pose.index_distal_curl = saved[2]
	dock.gizmo.begin_drag(101)
	dock.gizmo.drag(101, cam, cam.unproject_position(goal))
	dock.gizmo.end_drag(101, false)
	var reached: Vector3 = avatar.global_transform * (dock.gizmo.get_handles()[101] as Vector3)
	_check(draft.controller_pose.index_proximal_curl > curl_before + deg_to_rad(10.0)
		and reached.distance_to(goal) < 0.01,
		"dragging the tip closes the index (%.1f° → %.1f°, %.1f mm from the goal)" % [
		rad_to_deg(curl_before), rad_to_deg(draft.controller_pose.index_proximal_curl),
		reached.distance_to(goal) * 1000.0])
	dock.select_final_pose("thumb_buttons")
	_check(dock.gizmo.get_handles().has(120), "the avatar's thumb has a roll handle")
	dock.set_roll(0, 0, deg_to_rad(12.0))
	_check(is_equal_approx(draft.thumb_roll.x, deg_to_rad(12.0)), "the roll slider")
	var thumb_controls: Dictionary = dock.get("_finger_controls")[0]
	_check(thumb_controls["params"].size() == 5 and (thumb_controls["params"][4] as Control).visible
		and (thumb_controls["rest"] as Control).visible,
		"the avatar's thumb shows its twist and copy-from-rest sliders")
	dock.set_pose_value("thumb_metacarpal_twist", deg_to_rad(10.0))
	_check(is_equal_approx(draft.controller_pose.thumb_metacarpal_twist, deg_to_rad(10.0)),
		"the thumb twist slider")
	var rest_before := draft.thumb_rest_relative
	dock.set_pose_value("thumb_rest_relative", 0.6)
	_check(is_equal_approx(draft.thumb_rest_relative, 0.6) and "thumb_buttons" in dock.unapplied
		and "fist" in dock.unapplied, "the copy-from-rest slider changes the draft's thumb")
	var draft_history := undo.get_history_undo_redo(undo.get_object_history_id(draft))
	draft_history.undo()
	_check(is_equal_approx(draft.thumb_rest_relative, rest_before), "copy from rest: undo")
	draft_history.redo()

	# Check.
	dock.check_now()
	print("  check: ", dock.report_text.replace("\n", " | "))
	_check(dock.report_text.contains("Hand closed"), "the check reports the fist")

	# Apply one pose: the profile is saved and the avatar uses it.
	_check(dock.save_profile(PROFILE) == OK, "the profile is saved as a file")
	_check(dock.apply_pose("trigger_touch") == OK, "'Apply pose' works")
	var profile: GXDKHandProfile = dock.profile
	_check(avatar.arms_hand_profile == profile, "the avatar takes the profile")
	_check(profile.controller_pose != null and is_equal_approx(
		profile.controller_pose.index_distal_curl, draft.controller_pose.index_distal_curl)
		and not profile.controller_pose.resource_path.begins_with("res://addons/"),
		"the applied pose is the profile's own copy")
	_check(not "trigger_touch" in dock.unapplied
		and dock.unapplied.size() == now_unapplied.size() - 1,
		"only the applied pose leaves the list of unapplied ones")
	var loaded := ResourceLoader.load(PROFILE, "", ResourceLoader.CACHE_MODE_IGNORE) \
		as GXDKHandProfile
	_check(loaded != null and loaded.controller_pose != null and is_equal_approx(
		loaded.controller_pose.index_distal_curl, draft.controller_pose.index_distal_curl)
		and loaded.thumb_roll.is_zero_approx() and loaded.thumb_up_pose == null
		and is_equal_approx(loaded.thumb_rest_relative, profile.thumb_rest_relative)
		and not is_equal_approx(loaded.thumb_rest_relative, 0.6),
		"the saved file has the applied pose and not the unapplied roll, copy or thumb up")
	_check(GXDKHandProfile.get_default_pose("controller").index_distal_curl
		== ResourceLoader.load(GXDKHandProfile.DEFAULT_POSES["controller"], "",
		ResourceLoader.CACHE_MODE_IGNORE).index_distal_curl, "the kit's pose file is untouched")

	if _capturing():
		dock.select_final_pose("trigger_touch")
		await _capture_dock(dock, OS.get_environment("GXDK_CAPTURE").path_join("dock.png"))

	# Reset drops the unapplied roll.
	dock.reset()
	_check(draft.thumb_roll.is_zero_approx() and dock.unapplied.is_empty()
		and is_equal_approx(draft.controller_pose.thumb_metacarpal_twist, 0.0),
		"Reset brings the draft back to the profile")

	# "Thumb up" is off in game until it is applied.
	dock.select_final_pose("thumb_up")
	_check(profile.thumb_up_pose == null and is_equal_approx(dock.preview[0]["thumb_up"], 1.0),
		"'Thumb up' is previewed and the profile has none yet")
	_check(dock.apply_pose("thumb_up") == OK and profile.thumb_up_pose != null
		and not profile.thumb_up_pose.resource_path.begins_with("res://addons/"),
		"applying 'Thumb up' gives the profile its own thumb up")


	# An empty node: the GXDK hands, only while editing.
	sel.clear()
	sel.add_node(scene.get_node("Spot"))
	await _frames(3)
	var spot_node := scene.get_node("Spot")
	var hands := spot_node.get_children(true).filter(func(n: Node) -> bool:
		return n.name.begins_with("GXDKFingerPosePreview"))
	_check(dock.editing and dock.rig.kind == dock.rig.GXDK and hands.size() == 2,
		"an empty node gets the two GXDK hands")
	_check(avatar.get_skeleton().get_children(true).filter(func(n: Node) -> bool:
		return n.name.begins_with("GXDKFingerPosePreview")).is_empty(),
		"the avatar's preview modifier is gone")
	_other_tab(dock)
	await _frames(3)
	_check(not dock.editing and spot_node.get_children(true).is_empty(),
		"leaving the tab removes the GXDK hands")
	EditorInterface.save_scene()
	var text := FileAccess.get_file_as_string(SCENE)
	_check(not text.contains("GXDKFingerPosePreview") and text.contains("arms_hand_profile"),
		"the scene saves the profile and nothing of the preview")
	cam.queue_free()
	_finish()


func _tab_front(dock: Control) -> void:
	var node: Node = dock
	while node.get_parent():
		var parent := node.get_parent()
		if parent is TabContainer:
			(parent as TabContainer).current_tab = node.get_index()
		node = parent


func _other_tab(dock: Control) -> void:
	var node: Node = dock
	while node.get_parent():
		var parent := node.get_parent()
		if parent is TabContainer:
			(parent as TabContainer).current_tab = 0 if node.get_index() != 0 else 1
			return
		node = parent


func _capturing() -> bool:
	if OS.get_environment("GXDK_CAPTURE").is_empty():
		return false
	return DisplayServer.get_name() != "headless"


# The pictures of the manual: the avatar's right hand in each final pose of the first proposal,
# seen from the thumb's side by a camera of its own that shares the editor's 3D world.
func _capture_hands(dock: Control, avatar: GXDKPlayerAvatar, folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var view := SubViewport.new()
	view.size = Vector2i(640, 480)
	view.world_3d = EditorInterface.get_editor_viewport_3d(0).world_3d
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var cam := Camera3D.new()
	cam.near = 0.01
	cam.fov = 40.0
	view.add_child(cam)
	var light := DirectionalLight3D.new()
	view.add_child(light)
	EditorInterface.get_base_control().add_child(view)
	var skel := avatar.get_skeleton()
	var shapes: Dictionary = dock.rig.shapes(1, skel)
	var palm: Transform3D = skel.global_transform * (shapes["palm"] as Transform3D)
	var eye := (palm.origin + palm.basis.x.normalized() * 0.24
			+ palm.basis.z.normalized() * 0.12 + palm.basis.y.normalized() * 0.04)
	cam.look_at_from_position(eye, palm.origin + palm.basis.y.normalized() * 0.03)
	light.look_at_from_position(eye + Vector3.UP * 0.3, palm.origin)
	dock.set_side(1)
	for final_name: String in ["rest", "fist", "trigger_touch", "trigger_pressed", "grip_pressed",
			"thumb_buttons", "holding"]:
		dock.select_final_pose(final_name)
		await _frames(6)
		await RenderingServer.frame_post_draw
		view.get_texture().get_image().save_png(folder.path_join("hand_%s.png" % final_name))
	dock.set_side(2)
	dock.select_final_pose("rest")
	view.queue_free()


func _capture_dock(dock: Control, path: String) -> void:
	_tab_front(dock)
	var scroll := dock.find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer
	var box := scroll.get_child(0) as Control
	await _frames(5)
	# The dock does not fit in the window: it is captured in pieces while scrolling and stitched.
	var rect := Rect2i(scroll.get_global_rect())
	var bar := scroll.get_v_scroll_bar()
	var width := rect.size.x - (int(bar.size.x) if bar.visible else 0)
	var height := int(box.size.y)
	var image := Image.create(width, height, false, Image.FORMAT_RGBA8)
	var y := 0
	while y < height:
		scroll.scroll_vertical = y
		await _frames(3)
		await RenderingServer.frame_post_draw
		var shot := get_viewport().get_texture().get_image()
		shot.convert(Image.FORMAT_RGBA8)
		var top := scroll.scroll_vertical
		image.blit_rect(shot, Rect2i(rect.position, Vector2i(width, rect.size.y)), Vector2i(0, top))
		if top + rect.size.y >= height:
			break
		y = top + rect.size.y
	scroll.scroll_vertical = 0
	image.save_png(path)
	print("  screenshot: ", path, " ", image.get_size())


func _finish() -> void:
	if _fails.is_empty():
		print("OK editor_finger_pose")
	else:
		print("FAIL editor_finger_pose: %s" % "; ".join(_fails))
	get_tree().quit(0 if _fails.is_empty() else 1)
