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

# The loading screen's logo spins in the editor: saving a scene must not keep its turn (P37),
# neither in the kit's own scene nor in a scene that instances it with editable children.

const SCENE := "res://loading_screen_save_test.tscn"
const LOADING_SCREEN := "res://addons/gxdk_advance/staging/loading_screen/gxdk_loading_screen.tscn"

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


func _run() -> void:
	await _frames(10)
	var root := Node3D.new()
	root.name = "LoadingScreenSaveTest"
	var screen := (load(LOADING_SCREEN) as PackedScene).instantiate()
	root.add_child(screen)
	screen.owner = root
	# With editable children, as a game's main scene that reaches inside the loading screen: only
	# then are the instance's children saved as overrides.
	root.set_editable_instance(screen, true)
	var packed := PackedScene.new()
	packed.pack(root)
	root.free()
	ResourceSaver.save(packed, SCENE)
	EditorInterface.get_resource_filesystem().update_file(SCENE)

	for path in [SCENE, LOADING_SCREEN]:
		await _open_scene(path)
		var edited := EditorInterface.get_edited_scene_root()
		_check(edited != null and edited.scene_file_path == path, "%s open" % path)
		if edited == null:
			continue
		var logo := edited.find_child("SpinningLogo", true, false) as Node3D
		await _frames(20)
		_check(logo != null and not is_zero_approx(logo.rotation.y),
			"%s: the logo spins in the editor" % path)
		EditorInterface.save_scene()
		await _frames(5)
		var text := FileAccess.get_file_as_string(path)
		var i := text.find("[node name=\"SpinningLogo\"")
		var j := text.find("\n[", i + 1)
		var block := text.substr(i, j - i) if i >= 0 else ""
		if path == SCENE:
			# Godot 4.8 also saves copies of the local-to-scene materials and meshes of an
			# instance with editable children: engine behaviour with the same values, not checked.
			_check(not block.contains("transform"),
				"%s: the instance keeps no override of the logo's turn" % path)
		else:
			_check(i >= 0 and block.contains("Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1,"),
				"%s: the logo is saved without its turn" % path)
		var before := logo.rotation.y if logo else 0.0
		await _frames(5)
		_check(logo != null and not is_zero_approx(logo.rotation.y)
			and not is_equal_approx(logo.rotation.y, before),
			"%s: the logo keeps spinning after saving" % path)
		EditorInterface.close_scene()
		await _frames(5)
	await _finish()


func _finish() -> void:
	if EditorInterface.get_edited_scene_root() != null:
		EditorInterface.close_scene()
		await _frames(5)
	if FileAccess.file_exists(SCENE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SCENE))
	if _fails.is_empty():
		print("OK editor_loading_screen_save")
	else:
		print("FAIL editor_loading_screen_save: %s" % "; ".join(_fails))
	get_tree().quit(0 if _fails.is_empty() else 1)
