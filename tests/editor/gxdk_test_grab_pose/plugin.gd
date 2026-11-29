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

# Test of the "GXDK Grab Pose" dock inside the headless editor. It sets up a scene with a rigid
# box, uses the dock as the user would and checks the result. It prints OK or FAIL and closes the
# editor.

const SCENE := "res://grab_pose_test_box.tscn"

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
	var body := RigidBody3D.new()
	body.name = "Box"
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var box := BoxShape3D.new()
	box.size = Vector3(0.06, 0.2, 0.06)
	cs.shape = box
	body.add_child(cs)
	cs.owner = body
	var ps := PackedScene.new()
	ps.pack(body)
	ResourceSaver.save(ps, SCENE)
	body.free()
	EditorInterface.open_scene_from_path(SCENE)
	await _frames(10)
	var scene := EditorInterface.get_edited_scene_root()
	var dock = EditorInterface.get_base_control().find_child("GXDK Grab Pose", true, false)
	_check(dock != null, "the 'GXDK Grab Pose' dock is in the editor")
	_check(scene != null and scene.name == "Box", "scene open")
	if dock == null or scene == null:
		_finish()
		return
	var plain := Node.new()
	_check(dock.handles(scene) and not dock.handles(plain), "handles(): bodies yes, nodes no")
	plain.free()
	var sel := EditorInterface.get_selection()
	sel.clear()
	sel.add_node(scene)
	await _frames(3)
	# Camera 1 m in front of the box, looking at it.
	var cam := Camera3D.new()
	EditorInterface.get_base_control().add_child(cam)
	cam.global_transform = Transform3D(Basis(), Vector3(0, 0.01, 1.0))
	var center := cam.get_viewport().get_visible_rect().size * 0.5
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = center
	_check(dock.forward_3d_gui_input(cam, click) == AFTER_GUI_INPUT_PASS,
		"without 'Pick point' the click goes to the editor")
	dock._pick_button.button_pressed = true
	dock._on_pick_toggled()
	_check(dock.forward_3d_gui_input(cam, click) == AFTER_GUI_INPUT_STOP,
		"with 'Pick point' the dock takes the click")
	await _frames(3)
	var point: GXDKGrabPoint = dock.get_point()
	_check(point != null and point.get_parent() == scene and point.owner == scene,
		"the click creates a GXDKGrabPoint child of the box, saveable")
	if point == null and _capturing():
		# With a window, the simulated click does not always arrive: for the screenshot placing the
		# hand is enough.
		dock.place_hand(Vector3(0, 0, 0.03), Vector3.BACK, Basis())
		await _frames(3)
		point = dock.get_point()
	if point == null:
		_finish()
		return
	_check(point.left_hand and not point.right_hand and point.show_hand,
		"left hand point, with the hand shown")
	var poses := point.finger_poses
	_check(poses != null and poses.thumb_enabled and poses.little_enabled, "poses with the 5 fingers")
	var solver := GXDKFingerPoseSolver.create(0)
	var surface := GXDKGrabSurface.from_body(scene)
	var d := solver.get_distances(surface, point.global_transform, poses)
	print("  gaps: ", d)
	var touching := 0
	for i in 5:
		if d[i] < 0.002:
			touching += 1
	_check(d[5] > 0.0 and touching >= 4 and d[0] > 0.0 and d[1] > 0.0,
		"the palm does not go through and at least 4 fingers touch (%d)" % touching)
	var palm := point.global_transform * solver.get_palm_point()
	_check(absf(palm.z - 0.03) < 0.01, "the palm, on the front face (z %.3f)" % palm.z)
	_check(not dock._pick_button.button_pressed, "'Pick point' turns off after the click")
	print("  report: ", dock.get_report_text())

	# Fine tuning of a finger, with undo.
	var undo := get_undo_redo()
	dock.set_pose_value("index_proximal_curl", deg_to_rad(10.0))
	_check(is_equal_approx(point.finger_poses.index_proximal_curl, deg_to_rad(10.0)),
		"the slider changes the index's base")
	var before_xform := point.transform
	dock.rotate_hand(15.0)
	_check(not point.transform.is_equal_approx(before_xform), "rotating the hand moves it")
	dock.move_hand(0.001)
	undo.get_history_undo_redo(undo.get_object_history_id(point)).undo()
	undo.get_history_undo_redo(undo.get_object_history_id(point)).undo()
	_check(point.transform.is_equal_approx(before_xform), "undo brings the hand back")

	# Solve the fingers again and switch hands.
	dock.solve_fingers()
	dock.set_hand(1)
	_check(point.right_hand and not point.left_hand, "switch to the right hand")
	var solver_r := GXDKFingerPoseSolver.create(1)
	var palm_r := point.global_transform * solver_r.get_palm_point()
	_check(palm_r.distance_to(palm) < 0.01, "the other hand's palm stays in place")
	var dr := solver_r.get_distances(surface, point.global_transform, point.finger_poses)
	_check(dr[5] > 0.0, "the right palm does not go through")
	dock.set_hand(0)

	# Mirror for the other hand.
	dock.mirror_point()
	var points := scene.find_children("*", "GXDKGrabPoint", false, false)
	_check(points.size() == 2, "mirroring creates a second point (%d)" % points.size())
	var other: GXDKGrabPoint = dock.get_point()
	_check(other != point and other.right_hand and not other.left_hand,
		"the mirrored point is a right hand one")
	var dm := solver_r.get_distances(surface, other.global_transform, other.finger_poses)
	print("  mirrored gaps: ", dm)
	_check(dm[5] > 0.0 and dm[0] > 0.0, "the mirror does not go through")

	# Pick a point in the list.
	dock._on_point_selected(0)
	await _frames(2)
	_check(dock.get_point() == points[0], "the list picks the point")

	# Screenshot of the dock for the documentation, only with a window and GXDK_CAPTURE=<.png path>.
	if _capturing():
		await _capture_dock(dock, OS.get_environment("GXDK_CAPTURE"))

	# Save and load again.
	EditorInterface.save_scene()
	await _frames(3)
	var saved := (ResourceLoader.load(SCENE, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene) \
		.instantiate()
	var p1 := saved.get_node_or_null(NodePath(point.name)) as GXDKGrabPoint
	_check(p1 != null and p1.finger_poses != null, "what was saved loads in a GXDKGrabPoint")
	if p1:
		_check(p1.transform.is_equal_approx(point.transform), "with its transform")
		_check(is_equal_approx(p1.finger_poses.index_proximal_curl,
			point.finger_poses.index_proximal_curl), "and its poses")
	saved.free()
	cam.queue_free()
	_finish()


func _capturing() -> bool:
	if OS.get_environment("GXDK_CAPTURE").is_empty():
		return false
	return DisplayServer.get_name() != "headless"


func _capture_dock(dock: Control, path: String) -> void:
	# Dock tab to the front.
	var node: Node = dock
	while node.get_parent():
		var parent := node.get_parent()
		if parent is TabContainer:
			(parent as TabContainer).current_tab = node.get_index()
		node = parent
	var scroll := dock.find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer
	var box := scroll.get_child(0) as Control
	await _frames(5)
	# The dock does not fit in the window: it is captured in pieces while scrolling and stitched.
	var view := Rect2i(scroll.get_global_rect())
	var bar := scroll.get_v_scroll_bar()
	var width := view.size.x - (int(bar.size.x) if bar.visible else 0)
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
		image.blit_rect(shot, Rect2i(view.position, Vector2i(width, view.size.y)), Vector2i(0, top))
		if top + view.size.y >= height:
			break
		y = top + view.size.y
	scroll.scroll_vertical = 0
	image.save_png(path)
	print("  screenshot: ", path, " ", image.get_size())


func _finish() -> void:
	if _fails.is_empty():
		print("OK editor_grab_pose")
	else:
		print("FAIL editor_grab_pose: %s" % "; ".join(_fails))
	get_tree().quit(0 if _fails.is_empty() else 1)
