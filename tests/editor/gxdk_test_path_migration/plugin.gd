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

# Test of the path migration entry of GXDK Advance's plugin (patch P29, KIT-29) inside the
# headless editor: the "Project > Tools" item, the preview dialog, the rewrite once confirmed and
# the project settings the editor holds in memory. It never presses "Restart Now". It prints OK or
# FAIL and closes the editor.

const MIGRATION := "res://addons/gxdk_advance/tools/gxdk_path_migration.gd"
const OLD := "res://addons/" + "godot-xr-development-kit/"
const NEW := "res://addons/gxdk_advance/"
const FOLDER := "res://migration_test"
const SCENE := FOLDER + "/old_paths.tscn"
const AUTOLOAD := "autoload/GXDKMigrationTest"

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
	var migration = load(MIGRATION)
	_check(_menu_has(migration.MENU_NAME), "'%s' is in Project > Tools" % migration.MENU_NAME)

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(FOLDER))
	var file := FileAccess.open(SCENE, FileAccess.WRITE)
	file.store_string("[gd_scene format=3]\n\n[ext_resource type=\"Script\" " +
		"path=\"%sdebug/gxdk_free_camera.gd\" id=\"1\"]\n\n" % OLD +
		"[node name=\"Main\" type=\"Node3D\"]\nscript = ExtResource(\"1\")\n")
	file.close()
	ProjectSettings.set_setting(AUTOLOAD, "*%sdebug/gxdk_desktop_simulator.gd" % OLD)

	migration.open_editor_dialog()
	await _frames(2)
	var preview := _dialog()
	_check(preview != null and preview.dialog_text.contains(SCENE),
		"the preview dialog lists %s" % SCENE)
	_check(FileAccess.get_file_as_string(SCENE).contains(OLD), "the preview writes nothing")
	if preview:
		preview.get_ok_button().pressed.emit()
		await _frames(2)
	_check(FileAccess.get_file_as_string(SCENE).contains(NEW + "debug/gxdk_free_camera.gd"),
		"confirming rewrites the scene")
	_check(str(ProjectSettings.get_setting(AUTOLOAD)) == "*%sdebug/gxdk_desktop_simulator.gd" % NEW,
		"the autoload held in memory is rewritten")
	var done := _dialog()
	_check(done != null and done.get_ok_button().text == "Restart Now",
		"a dialog offers to restart the editor")
	if done:
		done.hide()

	ProjectSettings.set_setting(AUTOLOAD, null)
	ProjectSettings.save()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SCENE))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FOLDER))
	_finish()


func _menu_has(text: String) -> bool:
	for node in _all(EditorInterface.get_base_control()):
		if node is PopupMenu:
			var menu := node as PopupMenu
			for i in menu.item_count:
				if menu.get_item_text(i) == text:
					return true
	return false


func _dialog() -> AcceptDialog:
	for node in _all(get_tree().root):
		if node is AcceptDialog and node.visible and node.title == "GXDK Advance: Migrate Paths":
			return node
	return null


func _all(node: Node) -> Array[Node]:
	var out: Array[Node] = [node]
	for child in node.get_children(true):
		out.append_array(_all(child))
	return out


func _finish() -> void:
	if _fails.is_empty():
		print("OK editor_path_migration")
	else:
		print("FAIL editor_path_migration: %s" % "; ".join(_fails))
	get_tree().quit(0 if _fails.is_empty() else 1)
