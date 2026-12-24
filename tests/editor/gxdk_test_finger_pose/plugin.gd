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
# saved in the scene. On the avatar and on the GXDK hands it checks that the preview evaluates
# the rig only after a change and writes nothing while nothing changes (fork issue #90). Also:
# a finger of another pose is set apart in a controller state and applied with it (fork issue
# #105), applying into an existing profile file keeps its other poses and a backup (#106), an
# avatar that lost its model builds it again and the dock never edits the GXDK hands instead
# (#107), and a parent of the avatar proposes it (#108). With a
# window and GXDK_CAPTURE=<folder> it also saves the pictures of the user manual. It prints OK
# or FAIL and closes the editor.

const SCENE := "res://finger_pose_test.tscn"
const PROFILE := "res://finger_pose_test_profile.tres"
const SKIN := "res://finger_pose_test_skin.tres"
const ARMS_MODEL := "res://tests/models/gxdk_test_mannequin_arms.glb"

var _fails: Array[String] = []


func _enter_tree() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


# Opens the scene [param path] and waits until it is the edited one and stays so: the editor may
# still be opening the scenes of its last session (another editor test's), which come to the
# front later.
func _open_scene(path: String) -> void:
	for attempt in 20:
		EditorInterface.open_scene_from_path(path)
		for wait in 2:
			await _frames(10)
			var root := EditorInterface.get_edited_scene_root()
			if root == null or root.scene_file_path != path:
				break
			if wait == 1:
				return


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
	for file: String in [PROFILE, SKIN]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	await _open_scene(SCENE)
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
	await _test_idle_preview(dock, [skel], "avatar")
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
		and src.get("inherited", false)
		and dock.finger_sources[1]["final"]["name"] == "trigger_touch"
		and middle_label.is_visible_in_tree() and middle_label.text.contains("inherited from")
		and middle_label.text.contains("Hand at rest"),
		"on 'Index on the trigger' the middle is shown, inherited from 'Hand at rest'")
	var relaxed: GXDKFingerPoses = draft.get_pose("relaxed")
	var middle_before: float = relaxed.middle_proximal_curl
	var state_pose: GXDKFingerPoses = draft.get_state_pose("trigger_touch")
	dock.set_pose_value("middle_proximal_curl", deg_to_rad(40.0))
	src = dock.finger_sources[2]
	_check(is_equal_approx(relaxed.middle_proximal_curl, middle_before)
		and draft.has_state_finger("trigger_touch", 2)
		and is_equal_approx(state_pose.middle_proximal_curl, deg_to_rad(40.0))
		and src.get("own", false) and src["edited"] == state_pose
		and "trigger_touch" in dock.unapplied
		and (dock._finger_controls[2]["inherit"] as Control).visible,
		"its slider sets the middle apart in 'Index on the trigger' only (#105)")
	undo.get_history_undo_redo(undo.get_object_history_id(draft)).undo()
	_check(not draft.has_state_finger("trigger_touch", 2)
		and (dock.finger_sources[2] as Dictionary).get("inherited", false),
		"setting a finger apart: undo")
	dock.select_final_pose("thumb_rest")
	src = dock.finger_sources[1]
	_check(not src.get("inherited", false) and src["edited"] == relaxed,
		"'Thumb at rest' shows the other fingers of 'Hand at rest' (the same state)")
	dock.select_final_pose("trigger_touch")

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
	await _test_joint_handles(dock, avatar, cam)
	await _test_focus_view(dock, avatar)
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

	# Fork issue #105, its acceptance case: in "Thumb up" the index curled, "Hand at rest" as it
	# was.
	dock.select_final_pose("thumb_up")
	var rest_index: float = draft.relaxed_pose.index_proximal_curl
	# Fork issue #110: the source is also next to each slider.
	var index_sliders: Array = dock._finger_controls[1]["params"]
	_check(index_sliders.all(func(sl: EditorSpinSlider) -> bool:
			return sl.label.contains("inherited from Hand at rest")),
		"'Thumb up': each index slider says it is inherited from 'Hand at rest' (#110)")
	dock.set_pose_value("index_proximal_curl", deg_to_rad(80.0))
	_check(index_sliders.all(func(sl: EditorSpinSlider) -> bool:
			return sl.label.contains("this pose") and not sl.label.contains("inherited")),
		"'Thumb up': after an edit each index slider says it is of this pose (#110)")
	var up_index: Dictionary = dock.finger_sources[1]
	_check(up_index.get("own", false) and draft.has_state_finger("thumb_up", 1)
		and is_equal_approx(draft.relaxed_pose.index_proximal_curl, rest_index)
		and (dock._finger_controls[1]["label"] as Label).text.contains("its own"),
		"'Thumb up': the index is curled in it only")
	dock.select_final_pose("rest")
	_check(dock.finger_sources[1]["edited"] == draft.relaxed_pose
		and is_equal_approx(draft.relaxed_pose.index_proximal_curl, rest_index)
		and not "rest" in dock.unapplied, "'Hand at rest' keeps its index")
	var c_up: Array = rig.final_closures(rig.find_final_pose("thumb_up"))
	rig.controller.use_profile(draft)
	_check(is_equal_approx(rig.controller.get_finger_values(1, c_up[0], c_up[1])[1],
		deg_to_rad(80.0)), "the game's blend shows it in 'Thumb up'")

	# "Thumb up" is off in game until it is applied.
	dock.select_final_pose("thumb_up")
	_check(profile.thumb_up_pose == null and is_equal_approx(dock.preview[0]["thumb_up"], 1.0),
		"'Thumb up' is previewed and the profile has none yet")
	_check(dock.apply_pose("thumb_up") == OK and profile.thumb_up_pose != null
		and not profile.thumb_up_pose.resource_path.begins_with("res://addons/"),
		"applying 'Thumb up' gives the profile its own thumb up")
	var saved_up := ResourceLoader.load(PROFILE, "", ResourceLoader.CACHE_MODE_IGNORE) \
		as GXDKHandProfile
	_check(profile.has_state_finger("thumb_up", 1) and saved_up.has_state_finger("thumb_up", 1)
		and is_equal_approx(saved_up.get_state_pose("thumb_up").index_proximal_curl,
			deg_to_rad(80.0))
		and is_equal_approx(saved_up.relaxed_pose.index_proximal_curl if saved_up.relaxed_pose
			else GXDKHandProfile.get_default_pose("relaxed").index_proximal_curl, rest_index),
		"'Apply pose' saves the index set apart in 'Thumb up', not in 'Hand at rest'")
	dock.inherit_finger(1)
	_check(not draft.has_state_finger("thumb_up", 1) and "thumb_up" in dock.unapplied,
		"'Inherit' makes the index inherit again (not applied yet)")
	dock.revert_pose()
	_check(draft.has_state_finger("thumb_up", 1) and not "thumb_up" in dock.unapplied,
		"Revert brings the applied index back")
	await _test_skin(dock, avatar, profile)
	await _test_avatar_lost(dock, scene, avatar)
	await _test_merge(dock, scene, avatar, profile)


	# An empty node: the GXDK hands, only while editing.
	sel.clear()
	sel.add_node(scene.get_node("Spot"))
	await _frames(3)
	var spot_node := scene.get_node("Spot")
	var hands := spot_node.get_children(true).filter(func(n: Node) -> bool:
		return n.name.begins_with("GXDKFingerPosePreview"))
	_check(dock.editing and dock.rig.kind == dock.rig.GXDK and hands.size() == 2,
		"an empty node gets the two GXDK hands")
	var hand_skels: Array[Skeleton3D] = []
	for h: Node in hands:
		hand_skels.append(h.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D)
	await _test_idle_preview(dock, hand_skels, "GXDK hands")
	dock.set_handle_detail(dock.gizmo.ROLL_HANDLES)
	var gxdk_handles: Dictionary = dock.gizmo.get_handles()
	var roll_kinds: Array = gxdk_handles.keys().map(dock.gizmo.handle_kind).filter(
		func(k: int) -> bool: return k >= dock.gizmo.ROLL or k == dock.gizmo.THUMB_ROLL)
	_check(gxdk_handles.has(dock.gizmo.handle_id(1, dock.gizmo.BEND + 1, 1))
		and roll_kinds.is_empty(), "the GXDK hand has a handle per phalanx and none for the roll")
	_check(dock.recompute_skin() == null and not (dock.get("_skin_box") as Control).visible,
		"the GXDK hand has no skin to compute again")
	_check(await dock.focus_view(), "Focus view on the GXDK hands of the empty node")
	_check(dock.editing and dock.target == spot_node, "... which is still edited")
	dock.set_handle_detail(dock.gizmo.JOINT_HANDLES)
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


# Fork issue #90: the preview modifiers of [param skels] evaluate the rig only after a change
# (once per side), write nothing in still frames (the skin, and so the viewport, is left alone
# unless other modifiers update it every frame) and, when the skeleton's own pose changes, write
# the cached rotations again: the same as a fresh evaluation.
func _test_idle_preview(dock: Control, skels: Array[Skeleton3D], what: String) -> void:
	var mods: Array = []
	for sk in skels:
		mods.append_array(sk.get_children(true).filter(func(n: Node) -> bool:
			return n.name.begins_with("GXDKFingerPosePreview")))
	_check(mods.size() == skels.size(), "%s: one preview modifier per skeleton" % what)
	if mods.size() != skels.size():
		return
	var evals := func() -> int:
		var n := 0
		for m: Node in mods:
			n += m.get("evaluations")
		return n
	var updates := [0]
	var count := func() -> void: updates[0] += 1
	for sk in skels:
		sk.skeleton_updated.connect(count)
	dock.set_closure(0.6)
	await _frames(3)
	var after_change: int = evals.call()
	updates[0] = 0
	await _frames(20)
	var live := mods.any(func(m: Node) -> bool: return m.get("_live"))
	print("  %s: %d evaluations in 20 still frames, %d skin updates (others update the skin "
		% [what, evals.call() - after_change, updates[0]] + "every frame: %s)" % live)
	_check(evals.call() == after_change, "%s: no evaluation while nothing changes" % what)
	_check(live or updates[0] == 0, "%s: no skin update while nothing changes" % what)
	dock.set_closure(0.9)
	await _frames(2)
	_check(evals.call() - after_change == dock.sides.size(),
		"%s: a change evaluates each side once (%d)" % [what, evals.call() - after_change])
	# The skin's pose of the fingers now (fresh evaluation), then after the skeleton's own pose
	# changes (cached rotations).
	var sk: Skeleton3D = skels[0]
	var fresh: Array[Quaternion] = []
	var capture := func(into: Array[Quaternion]) -> void:
		into.clear()
		for b in sk.get_bone_count():
			into.append(sk.get_bone_pose_rotation(b))
	var cap_fresh := capture.bind(fresh)
	sk.skeleton_updated.connect(cap_fresh)
	dock.set_closure(0.7)
	await _frames(2)
	sk.skeleton_updated.disconnect(cap_fresh)
	var replayed: Array[Quaternion] = []
	var cap_replayed := capture.bind(replayed)
	sk.skeleton_updated.connect(cap_replayed)
	var root_bone := 0
	var before: Vector3 = sk.get_bone_pose_position(root_bone)
	var e0: int = evals.call()
	sk.set_bone_pose_position(root_bone, before + Vector3(0.0, 0.001, 0.0))
	await _frames(2)
	sk.skeleton_updated.disconnect(cap_replayed)
	sk.set_bone_pose_position(root_bone, before)
	var differ := 0
	var posed := 0
	for b in mini(fresh.size(), replayed.size()):
		if not fresh[b].is_equal_approx(replayed[b]):
			differ += 1
		if not fresh[b].is_equal_approx(sk.get_bone_pose_rotation(b)):
			posed += 1
	_check(posed > 0, "%s: the skin shows the fingers posed (%d bones turned)" % [what, posed])
	_check(not fresh.is_empty() and fresh.size() == replayed.size() and differ == 0
		and evals.call() == e0,
		"%s: a change of the skeleton's own pose shows the same fingers without evaluating (%d "
		% [what, differ] + "bones differ)")
	# What each editor frame cost before: the preview and an evaluation per side.
	var t := Time.get_ticks_usec()
	var shown: Array
	for i in 50:
		shown = dock.preview
	var preview_us := (Time.get_ticks_usec() - t) / 50.0
	var pv: Array = shown
	t = Time.get_ticks_usec()
	for i in 20:
		for s: int in dock.sides:
			dock.rig.evaluate(s, pv[0], pv[1])
	var evaluate_us := (Time.get_ticks_usec() - t) / 20.0
	print("  %s: per editor frame before #90: preview %.0f us + evaluation of %d sides %.0f us; "
		% [what, preview_us, dock.sides.size(), evaluate_us] + "now nothing while still")
	for k in skels:
		k.skeleton_updated.disconnect(count)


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


# The handles of each phalanx (fork issue #72): which ones show with each "Handles" choice, a
# drag of one phalanx's curl, the base phalanx's curl and spread, a roll, the sliders' limits, a
# finger that is not of the final pose, cancel and undo.
func _test_joint_handles(dock: Control, avatar: GXDKPlayerAvatar, cam: Camera3D) -> void:
	var gizmo: EditorNode3DGizmoPlugin = dock.gizmo
	var undo := get_undo_redo()
	var draft: GXDKHandProfile = dock.draft
	var pose := draft.controller_pose
	var bend: int = gizmo.BEND
	var roll: int = gizmo.ROLL
	var id := func(kind: int, f: int) -> int: return gizmo.handle_id(1, kind, f)
	var at := func(handle: int) -> Vector3:
		return avatar.global_transform * (gizmo.get_handles()[handle] as Vector3)
	var has := func(kinds: Array, f: int) -> bool:
		var handles: Dictionary = gizmo.get_handles()
		return kinds.all(func(k: int) -> bool:
			return handles.has(gizmo.handle_id(0, k, f)) and handles.has(gizmo.handle_id(1, k, f)))
	dock.select_final_pose("trigger_touch")
	_check(dock.handle_detail == gizmo.JOINT_HANDLES, "the dock starts with the joint handles")
	var all_bend := true
	for f in 5:
		all_bend = all_bend and has.call([gizmo.TIP, gizmo.SPREAD, bend, bend + 1, bend + 2], f)
	_check(all_bend, "a handle per phalanx on every finger of both hands, with the finger ones")
	_check(not gizmo.get_handles().keys().any(func(h: int) -> bool:
		return gizmo.handle_kind(h) >= roll), "no roll handles with 'Joints'")
	dock.set_handle_detail(gizmo.ROLL_HANDLES)
	var all_roll: bool = has.call([roll + 1, roll + 2], 0) and not gizmo.get_handles().has(
		id.call(roll, 0)) and gizmo.get_handles().has(id.call(gizmo.THUMB_ROLL, 0))
	for f in range(1, 5):
		all_roll = all_roll and has.call([roll, roll + 1, roll + 2], f)
	_check(all_roll, "with 'Joints and roll', a roll handle per phalanx (the thumb's "
		+ "metacarpal keeps its own)")
	dock.set_handle_detail(0)
	_check(not gizmo.get_handles().keys().any(func(h: int) -> bool:
		return gizmo.handle_kind(h) >= bend) and has.call([gizmo.TIP, gizmo.SPREAD], 1),
		"with 'Fingers', only the finger handles")
	dock.set_handle_detail(gizmo.ROLL_HANDLES)
	_check(gizmo.handle_name(id.call(bend + 1, 1)) == "Right index middle phalanx (curl)"
		and gizmo.handle_name(id.call(roll + 2, 0)) == "Right thumb tip phalanx (roll)"
		and gizmo.handle_name(id.call(bend, 2)) == "Right middle base phalanx (curl / spread)",
		"the handles have their names")

	# One phalanx: the index's middle one, 20 degrees more closed.
	var handle: int = id.call(bend + 1, 1)
	var here: Vector3 = at.call(handle)
	cam.look_at_from_position(here + Vector3(0.12, 0.2, 0.3), here)
	var before := [pose.index_proximal_curl, pose.index_intermediate_curl, pose.index_distal_curl,
		pose.index_spread]
	# Away from the limit it is at.
	var turn := deg_to_rad(-20.0 if before[1] > deg_to_rad(45.0) else 20.0)
	pose.index_intermediate_curl = before[1] + turn
	var goal: Vector3 = at.call(handle)
	pose.index_intermediate_curl = before[1]
	gizmo.begin_drag(handle)
	gizmo.drag(handle, cam, cam.unproject_position(goal))
	gizmo.end_drag(handle, false)
	_check(absf(pose.index_intermediate_curl - before[1] - turn) < deg_to_rad(1.5)
		and is_equal_approx(pose.index_proximal_curl, before[0])
		and is_equal_approx(pose.index_distal_curl, before[2])
		and is_equal_approx(pose.index_spread, before[3]),
		"dragging a phalanx's handle turns that phalanx alone (%.1f° → %.1f°)" % [
		rad_to_deg(before[1]), rad_to_deg(pose.index_intermediate_curl)])
	var pose_history := undo.get_history_undo_redo(undo.get_object_history_id(draft))
	pose_history.undo()
	_check(is_equal_approx(pose.index_intermediate_curl, before[1]), "phalanx drag: one undo step")
	pose_history.redo()
	_check(not is_equal_approx(pose.index_intermediate_curl, before[1]), "phalanx drag: redo")
	pose_history.undo()
	# Cancelled: nothing changes.
	gizmo.begin_drag(handle)
	gizmo.drag(handle, cam, cam.unproject_position(goal))
	gizmo.end_drag(handle, true)
	_check(is_equal_approx(pose.index_intermediate_curl, before[1]),
		"a cancelled drag changes nothing")
	# Far beyond what the joint gives: the slider's limit.
	handle = id.call(bend + 2, 1)
	var limits: Vector2 = dock.PARAM_RANGES[3]
	for sign_y: float in [1.0, -1.0]:
		gizmo.begin_drag(handle)
		gizmo.drag(handle, cam, cam.unproject_position(at.call(handle)) + Vector2(0, 4000 * sign_y))
		gizmo.end_drag(handle, true if sign_y < 0.0 else false)
		_check(rad_to_deg(pose.index_distal_curl) >= limits.x - 0.01
			and rad_to_deg(pose.index_distal_curl) <= limits.y + 0.01,
			"a drag far away stays within the slider's limits (%.1f°)"
			% rad_to_deg(pose.index_distal_curl))
		if sign_y > 0.0:
			pose_history.undo()

	# The base phalanx: curl and spread.
	handle = id.call(bend, 1)
	pose.index_proximal_curl = before[0] + deg_to_rad(15.0)
	pose.index_spread = before[3] + deg_to_rad(8.0)
	goal = at.call(handle)
	pose.index_proximal_curl = before[0]
	pose.index_spread = before[3]
	gizmo.begin_drag(handle)
	gizmo.drag(handle, cam, cam.unproject_position(goal))
	gizmo.end_drag(handle, false)
	var reached: Vector3 = at.call(handle)
	_check(reached.distance_to(goal) < 0.003
		and pose.index_proximal_curl > before[0] + deg_to_rad(8.0)
		and pose.index_spread > before[3] + deg_to_rad(3.0)
		and is_equal_approx(pose.index_intermediate_curl, before[1]),
		"the base phalanx's handle curls and spreads it (curl %+.1f°, spread %+.1f°, %.1f mm)" % [
		rad_to_deg(pose.index_proximal_curl - before[0]),
		rad_to_deg(pose.index_spread - before[3]), reached.distance_to(goal) * 1000.0])
	pose_history.undo()
	_check(is_equal_approx(pose.index_proximal_curl, before[0])
		and is_equal_approx(pose.index_spread, before[3]), "base phalanx drag: undo")

	# The roll of one phalanx (avatar).
	handle = id.call(roll + 1, 1)
	var roll_before := draft.index_roll
	draft.index_roll = roll_before + Vector3(0.0, deg_to_rad(25.0), 0.0)
	goal = at.call(handle)
	draft.index_roll = roll_before
	_check(goal.distance_to(at.call(handle)) > 0.002, "a phalanx's roll handle turns with its roll")
	gizmo.begin_drag(handle)
	gizmo.drag(handle, cam, cam.unproject_position(goal))
	gizmo.end_drag(handle, false)
	_check(absf(draft.index_roll.y - roll_before.y - deg_to_rad(25.0)) < deg_to_rad(3.0)
		and is_equal_approx(draft.index_roll.x, roll_before.x)
		and is_equal_approx(draft.index_roll.z, roll_before.z),
		"dragging it sets that phalanx's roll (%.1f°)" % rad_to_deg(draft.index_roll.y))
	pose_history.undo()
	_check(draft.index_roll.is_equal_approx(roll_before), "roll drag: undo")

	# A finger that is not of this final pose: its handles set it apart in this one (fork issue
	# #105), the pose it comes from does not change.
	var src: Dictionary = dock.finger_sources[2]
	var borrowed: GXDKFingerPoses = src["edited"]
	var middle_before := borrowed.middle_intermediate_curl
	handle = id.call(bend + 1, 2)
	borrowed.middle_intermediate_curl = middle_before + deg_to_rad(15.0)
	goal = at.call(handle)
	borrowed.middle_intermediate_curl = middle_before
	here = at.call(handle)
	cam.look_at_from_position(here + Vector3(0.12, 0.2, 0.3), here)
	gizmo.begin_drag(handle)
	gizmo.drag(handle, cam, cam.unproject_position(goal))
	gizmo.end_drag(handle, false)
	var state: String = dock.final_pose["name"]
	var own: GXDKFingerPoses = draft.get_state_pose(state)
	_check(src.get("inherited", false) and draft.has_state_finger(state, 2)
		and own.middle_intermediate_curl > middle_before + deg_to_rad(5.0)
		and is_equal_approx(borrowed.middle_intermediate_curl, middle_before),
		"a phalanx handle of a finger from another pose sets it apart in \"%s\" (%+.1f°), "
		% [dock.final_pose["label"], rad_to_deg(own.middle_intermediate_curl - middle_before),
		] + "not in \"%s\"" % src["final"]["label"])
	var draft_undo := undo.get_history_undo_redo(undo.get_object_history_id(draft))
	draft_undo.undo()
	draft_undo.undo()
	_check(not draft.has_state_finger(state, 2), "borrowed phalanx drag: undo")

	# The GXDK hand has no roll: no roll handles on it (checked on the empty node below).
	dock.set_handle_detail(gizmo.JOINT_HANDLES)
	await _frames(1)


# "Focus view" (fork issue #72): the 3D view centres on the hand shown, and the selection and
# the edit mode stay as they were.
func _test_focus_view(dock: Control, avatar: GXDKPlayerAvatar) -> void:
	var view_camera := EditorInterface.get_editor_viewport_3d(0).get_camera_3d()
	var selection := EditorInterface.get_selection()
	for side: int in [1, 0, 2]:
		dock.set_side(side)
		await _frames(2)
		var box: AABB = dock.get_hands_bounds()
		var ok: bool = await dock.focus_view()
		await _frames(40)
		var to_hand := box.get_center() - view_camera.global_position
		var forward := -view_camera.global_basis.z
		var off_axis := (to_hand - forward * to_hand.dot(forward)).length()
		var wanted: float = dock.focus_distance(box)
		_check(ok and box.has_volume() and off_axis < 0.02 and to_hand.dot(forward) > 0.0
			and absf(to_hand.length() - wanted) < wanted * 0.1 and to_hand.length() < 3.0,
			"Focus view centres the 3D view on %s and comes close (%.1f cm off its axis, %.2f m "
			% [dock.SIDE_NAMES[side].to_lower(), off_axis * 100.0, to_hand.length()]
			+ "away for a box of %.2f m)" % box.size.length())
		_check(dock.editing and dock.target == avatar
			and selection.get_selected_nodes() == ([avatar] as Array[Node]),
			"... and the avatar is still selected and edited")
		# On the avatar's own hands, not the GXDK ones (a game's report on #70).
		var skel := avatar.get_skeleton()
		var hand_bones := PackedInt32Array([-1, -1])
		for b in skel.get_bone_count():
			var bn := skel.get_bone_name(b).to_lower()
			if bn.ends_with("hand") and hand_bones[0 if bn.contains("left") else 1] < 0:
				hand_bones[0 if bn.contains("left") else 1] = b
		var far := 0.0
		for s2: int in ([side] if side < 2 else [0, 1]):
			var bone := hand_bones[s2]
			var wrist := skel.global_transform * skel.get_bone_global_pose(bone).origin \
				if bone >= 0 else Vector3(INF, INF, INF)
			far = maxf(far, box.get_center().distance_to(wrist) if side < 2 \
				else (0.0 if box.grow(0.1).has_point(wrist) else INF))
		_check(far < 0.25, "... on the avatar's own hands (%.2f m from its wrist; %s)" % [far,
			hand_bones])
	var sizes: Array[float] = []
	for side: int in [1, 2]:
		dock.set_side(side)
		sizes.append((dock.get_hands_bounds() as AABB).size.length())
	_check(sizes[1] > sizes[0] * 2.0, "with 'Both' the box holds the two hands")
	_check(avatar.get_children(true).all(func(n: Node) -> bool:
		return not n.name.begins_with("GXDKFingerPoseFocus")), "the focus helper is gone")


# The hand skin (fork issue #73): computed again from the finger bones, previewed on the model,
# saved as a file of the game that the profile uses, and removed.
func _test_skin(dock: Control, avatar: GXDKPlayerAvatar, profile: GXDKHandProfile) -> void:
	var copies := func() -> int:
		return GXDKHandSkin.skinned_meshes(avatar.get_model(), avatar.get_skeleton()).filter(
			func(mi: MeshInstance3D) -> bool: return mi.mesh != GXDKHandSkin.source_mesh(mi)).size()
	_check(dock.hand_skin == null and not dock.skin_preview and copies.call() == 0
		and (dock.get("_skin_box") as Control).visible,
		"an avatar model has the Skin section, and its own weights to start with")
	var skin: GXDKHandSkin = dock.recompute_skin(0.25, 0.9)
	_check(skin != null and skin.get_vertex_count() > 100 and dock.hand_skin == skin
		and is_equal_approx(skin.joint_blend, 0.25) and is_equal_approx(skin.amount, 0.9),
		"Recompute gives the hand's weights from its finger bones (%d vertices)"
		% (skin.get_vertex_count() if skin else 0))
	if skin == null:
		return
	_check(dock.skin_preview and copies.call() > 0, "... and previews them on the model")
	dock.select_final_pose("fist")
	await _frames(3)
	_check(dock.skin_preview and copies.call() > 0, "the preview stays while the poses are edited")
	dock.set_skin_preview(false)
	_check(copies.call() == 0 and profile.hand_skin == null,
		"with the preview off the model shows its own weights; nothing is saved yet")
	_check(dock.save_skin("res://addons/gxdk_advance/body/skin.tres") == ERR_FILE_NO_PERMISSION
		and profile.hand_skin == null, "the hand skin is not saved in the kit's folder")
	_check(dock.save_skin(SKIN) == OK and FileAccess.file_exists(SKIN)
		and profile.hand_skin == skin and skin.resource_path == SKIN,
		"'Save as' saves the hand skin as a file and the profile uses it")
	_check(FileAccess.get_file_as_string(PROFILE).contains(SKIN.get_file()),
		"the profile's file points at the hand skin's file")
	await _frames(5)
	_check(dock.editing and not dock.skin_preview and copies.call() > 0,
		"once saved the model shows it, as the game will")
	var model_file := ProjectSettings.globalize_path(ARMS_MODEL)
	_check(FileAccess.get_modified_time(model_file) < FileAccess.get_modified_time(
		ProjectSettings.globalize_path(SKIN)), "the imported model's file is not written")
	_check(dock.remove_skin() == OK and profile.hand_skin == null and copies.call() == 0
		and not FileAccess.get_file_as_string(PROFILE).contains(SKIN.get_file()),
		"'Remove' brings the model's own weights back and the profile forgets the hand skin")
	_check(dock.editing and dock.target == avatar, "the avatar is still edited")


# Fork issues #107 and #108: an avatar that forgets its model (as after a script reload) builds
# it again by itself; one that does not is never edited with the GXDK hands, and "Rebuild"
# brings it back; a parent of the avatar proposes it.
func _test_avatar_lost(dock: Control, scene: Node, avatar: GXDKPlayerAvatar) -> void:
	var sel := EditorInterface.get_selection()
	var kept: GXDKHandProfile = dock.draft
	avatar.set("_model", null)
	avatar.set("_skeleton", null)
	avatar.set("_built", false)
	await _frames(6)
	_check(avatar.get_skeleton() != null, "an avatar that forgot its model builds it again (#107)")
	_check(dock.editing and dock.target == avatar and dock.rig.kind == dock.rig.AVATAR
		and dock.draft == kept, "the dock goes on editing its model, with the same draft")
	sel.clear()
	await _frames(2)
	avatar.set("_skeleton", null)
	sel.add_node(avatar)
	await _frames(3)
	var previews := avatar.get_children(true).filter(func(n: Node) -> bool:
		return n.name.begins_with("GXDKFingerPosePreview"))
	_check(not dock.editing and dock.rebuild_target == avatar and previews.is_empty()
		and (dock.get("_rebuild_button") as Control).visible,
		"an avatar with a model and no skeleton is not edited with the GXDK hands: 'Rebuild'")
	_check(await dock.rebuild_avatar() and dock.editing and dock.target == avatar
		and dock.rig.kind == dock.rig.AVATAR, "'Rebuild model' builds it and edits its hands")
	sel.clear()
	sel.add_node(scene)
	await _frames(3)
	_check(not dock.editing and dock.suggested == avatar
		and (dock.get("_suggest_button") as Button).visible
		and (dock.get("_suggest_button") as Button).text.contains(avatar.name),
		"selecting the avatar's parent proposes the avatar (#108)")
	dock.edit_suggested()
	await _frames(3)
	_check(dock.editing and dock.target == avatar, "'Edit Avatar' edits the avatar's hands")


# Fork issue #106: applying a profile that has no file into an existing profile file changes
# only what is applied there and keeps a copy of the file before; another kind of file is
# refused.
func _test_merge(dock: Control, scene: Node, avatar: GXDKPlayerAvatar,
		profile: GXDKHandProfile) -> void:
	var sel := EditorInterface.get_selection()
	sel.clear()
	sel.add_node(scene.get_node("Spot"))
	await _frames(3)
	dock.new_profile()
	_check(dock.editing and dock.profile == null, "a new profile without a file on the GXDK hands")
	var other := "res://finger_pose_test_pose.tres"
	ResourceSaver.save(GXDKFingerPoses.new(), other)
	_check(dock.save_profile(other, true) == ERR_INVALID_DATA,
		"a file that is not a profile is refused")
	var before_text := FileAccess.get_file_as_string(PROFILE)
	var controller_before := profile.controller_pose.index_distal_curl
	dock.select_final_pose("fist")
	dock.set_pose_value("middle_distal_curl", deg_to_rad(33.0))
	_check(dock.save_profile(PROFILE, true) == OK and dock.profile == profile,
		"choosing the existing profile file edits that profile")
	_check(dock.apply_pose("fist") == OK, "'Apply pose' into it")
	var saved := ResourceLoader.load(PROFILE, "", ResourceLoader.CACHE_MODE_IGNORE) \
		as GXDKHandProfile
	_check(saved.controller_pose != null and is_equal_approx(saved.controller_pose.index_distal_curl,
		controller_before) and saved.thumb_up_pose != null
		and saved.has_state_finger("thumb_up", 1) and saved.closed_pose != null
		and is_equal_approx(saved.closed_pose.middle_distal_curl, deg_to_rad(33.0)),
		"only the applied pose changed in it; its other poses are kept")
	var backups := Array(DirAccess.get_files_at("res://")).filter(func(f: String) -> bool:
		return f.begins_with(PROFILE.get_file() + ".") and f.ends_with(".bak"))
	_check(backups.size() == 1 and FileAccess.get_file_as_string("res://" + backups[0])
		== before_text, "a copy of the file before is kept (%s)" % [backups])
	_check((dock.get("_message") as RichTextLabel).text.contains(".bak"),
		"the status names the copy")
	for f: String in backups:
		DirAccess.remove_absolute(ProjectSettings.globalize_path("res://" + f))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(other))
	sel.clear()
	sel.add_node(avatar)
	await _frames(3)


func _finish() -> void:
	if _fails.is_empty():
		print("OK editor_finger_pose")
	else:
		print("FAIL editor_finger_pose: %s" % "; ".join(_fails))
	get_tree().quit(0 if _fails.is_empty() else 1)
