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

# Test of the avatar's preview inside the headless editor (fork issue #74). A player rig whose
# hands are a subclass of GXDKAvatarCollisionHand, with a GXDKPlayerAvatar in IK_ARMS and the
# sample mannequin, is instanced in another scene. With the model in sight the GXDK hand meshes
# must stay hidden whatever rebuilds or shows them again (a property change, the hand's script
# reloading, the scene reopening), and show again in GXDK_HANDS; nothing of it is saved in the
# scene. It prints OK or FAIL and closes the editor.

const RIG := "res://avatar_preview_test_rig.tscn"
const SCENE := "res://avatar_preview_test.tscn"
const HAND_SCRIPT := "res://avatar_preview_test_hand.gd"
const RIG_SCENE := "res://addons/gxdk_advance/body/gxdk_avatar_character_body_3d.tscn"
const ARMS_MODEL := "res://tests/models/gxdk_test_mannequin_arms.glb"
const HAND_SOURCE := "@tool\nextends GXDKAvatarCollisionHand\n\n@export var extra := 0\n"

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


# The GXDK hand meshes of the edited scene's rig that are in sight.
func _visible_hands() -> int:
	var count := 0
	for hand: Node in _hands():
		var mesh := hand.get("_hand_mesh") as Node3D
		if mesh != null and mesh.visible:
			count += 1
	return count


func _hands() -> Array[Node]:
	var scene := EditorInterface.get_edited_scene_root()
	return [scene.get_node("Rig/XROrigin3D/LeftCollisionHand"),
		scene.get_node("Rig/XROrigin3D/RightCollisionHand")]


func _avatar() -> GXDKPlayerAvatar:
	return EditorInterface.get_edited_scene_root().get_node("Rig/XROrigin3D/GXDKPlayerAvatar")


func _run() -> void:
	await _frames(10)
	var file := FileAccess.open(HAND_SCRIPT, FileAccess.WRITE)
	file.store_string(HAND_SOURCE)
	file.close()
	EditorInterface.get_resource_filesystem().update_file(HAND_SCRIPT)
	var hand_script := load(HAND_SCRIPT) as Script
	# The rig: the kit's, with its hands as a subclass and the avatar in IK_ARMS.
	var rig := (load(RIG_SCENE) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	for hand_name: String in ["LeftCollisionHand", "RightCollisionHand"]:
		var hand := rig.get_node("XROrigin3D/" + hand_name)
		var side: int = hand.get("hand")
		hand.set_script(hand_script)
		hand.set("hand", side)
	var avatar := rig.get_node("XROrigin3D/GXDKPlayerAvatar") as GXDKPlayerAvatar
	avatar.arms_scene = load(ARMS_MODEL)
	avatar.mode = GXDKPlayerAvatar.Mode.IK_ARMS
	var packed := PackedScene.new()
	packed.pack(rig)
	ResourceSaver.save(packed, RIG)
	rig.free()
	# The scene that instances it.
	var root := Node3D.new()
	root.name = "AvatarPreviewTest"
	rig = (load(RIG) as PackedScene).instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE)
	rig.name = "Rig"
	root.add_child(rig)
	rig.owner = root
	packed = PackedScene.new()
	packed.pack(root)
	ResourceSaver.save(packed, SCENE)
	root.free()

	await _open_scene(SCENE)
	var scene := EditorInterface.get_edited_scene_root()
	_check(scene != null and scene.name == "AvatarPreviewTest", "scene open")
	if scene == null:
		await _finish()
		return
	_check(_hands()[0].get_script() == hand_script and _hands()[0].get("_hand_mesh") != null,
		"the rig's hands are the subclass and have their GXDK mesh")
	_check(_avatar().get_skeleton() != null, "the avatar shows its arms in the editor")
	_check(_visible_hands() == 0, "with IK arms the GXDK hands are hidden on opening the scene")

	# What shows or rebuilds the hand mesh must not bring it back.
	for hand: Node in _hands():
		hand.set("show_hand_mesh", false)
		hand.set("show_hand_mesh", true)
	await _frames(3)
	_check(_visible_hands() == 0, "... after show_hand_mesh is set again")
	for hand: Node in _hands():
		hand.set("hand", hand.get("hand"))
	await _frames(3)
	_check(_hands()[0].get("_hand_mesh") != null and _visible_hands() == 0,
		"... after the hand rebuilds its mesh")
	hand_script.source_code = HAND_SOURCE + "@export var more := 1\n"
	hand_script.reload(true)
	await _frames(5)
	_check("more" in _hands()[0], "the hand's script reloaded")
	_check(_hands()[0].get("_hand_mesh") != null and _visible_hands() == 0,
		"... after the hand's script reloads")
	_avatar().arms_scale = 1.1
	await _frames(5)
	_check(_visible_hands() == 0, "... after the avatar rebuilds its model")

	# GXDK_HANDS shows them; back to the arms hides them.
	_avatar().mode = GXDKPlayerAvatar.Mode.GXDK_HANDS
	await _frames(5)
	_check(_visible_hands() == 2, "with GXDK_HANDS the GXDK hands show")
	for hand: Node in _hands():
		hand.set("hand", hand.get("hand"))
	await _frames(3)
	_check(_visible_hands() == 2, "... and still after the hand rebuilds its mesh")
	_avatar().mode = GXDKPlayerAvatar.Mode.IK_ARMS
	await _frames(5)
	_check(_visible_hands() == 0, "back in IK_ARMS they hide again")
	_avatar().mode = GXDKPlayerAvatar.Mode.FULL_BODY
	await _frames(5)
	_check(_visible_hands() == 2,
		"FULL_BODY without a body model falls back to the GXDK hands, in sight")
	_avatar().mode = GXDKPlayerAvatar.Mode.IK_ARMS
	await _frames(5)

	# Saved and reopened: still hidden, and the scene keeps nothing of the preview.
	EditorInterface.save_scene()
	await _frames(3)
	var text := FileAccess.get_file_as_string(SCENE)
	_check(not text.contains("show_hand_mesh") and not text.contains("external_representation"),
		"the saved scene keeps nothing of the preview")
	EditorInterface.reload_scene_from_path(SCENE)
	await _frames(10)
	_check(_visible_hands() == 0 and _hands()[0].get("_hand_mesh") != null,
		"hidden after the scene is reopened")
	_check(_hands()[0].get("show_hand_mesh") == true,
		"show_hand_mesh is untouched")
	await _finish()


func _finish() -> void:
	# Nothing is left for the next editor test: the editor would open this scene again.
	if EditorInterface.get_edited_scene_root() != null:
		EditorInterface.close_scene()
		await _frames(5)
	for file: String in [SCENE, RIG, HAND_SCRIPT, HAND_SCRIPT + ".uid"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	if _fails.is_empty():
		print("OK editor_avatar_preview")
	else:
		print("FAIL editor_avatar_preview: %s" % "; ".join(_fails))
	get_tree().quit(0 if _fails.is_empty() else 1)
