#-------------------------------------------------------------------------------
# test_path_migration.gd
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

extends Node

## Headless test of the path migration tool (KIT-29, [code]tools/gxdk_migrate_paths.gd[/code]):
## [br]1. A fake game in [code]user://[/code] with the original GXDK's paths in a scene (with and
## without [code]uid=[/code], CRLF), a script, a C# script with a byte order mark, a shader, a
## resource and [code]project.godot[/code] (autoload and enabled plugin), plus files that must not
## change ([code].godot/[/code], the old kit folder, a [code].txt[/code], a Latin-1 script and a
## binary [code].scn[/code], both with the old path) and a bare mention in
## [code]export_presets.cfg[/code].
## [br]2. The command line with [code]--dry-run[/code], in a second Godot process on that game:
## it lists the changes and writes nothing.
## [br]3. The real run: only the [code]res://[/code] paths change, line endings and the byte
## order mark kept, the Latin-1 script reported and left byte for byte, the binary scene listed to
## re-save, warnings for the old folder and for the bare mention, no temporary file left behind
## (exit code 1, for the Latin-1 script); a second run changes nothing.
## [br]4. A scene that still has an old path with its [code]uid=[/code] loads the kit's file from
## [code]addons/gxdk_advance/[/code]: Godot resolves it by UID.
## Usage: [code]res://tests/test_path_migration.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const TOOLS := "res://addons/gxdk_advance/tools/"
const OLD := "res://addons/" + "godot-xr-development-kit/"
const NEW := "res://addons/gxdk_advance/"
const CHANGED := ["project.godot", "scenes/main.tscn", "scripts/player.gd",
	"scripts/Player.cs", "shaders/fade.gdshader", "data/pose.tres"]
## Summary line of the run (dry or real).
const SUMMARY := "8 paths in 6 files"

var _failures: Array[String] = []
var _game := ProjectSettings.globalize_path("user://path_migration_game")


func _ready() -> void:
	_make_game()
	var before := _snapshot()
	_test_dry_run(before)
	_test_run(before)
	_test_uid_resolution()
	_remove(_game)
	Bench.finish(get_tree(), "path_migration", _failures)


func _files() -> Dictionary:
	var old_folder := OLD.trim_prefix("res://").trim_suffix("/")
	return {
		"project.godot": "config_version=5\n\n[application]\n\nconfig/name=\"Fake game\"\n\n"
			+ "[autoload]\n\nDesktopSimulator=\"*%sdebug/gxdk_desktop_simulator.gd\"\n\n" % OLD
			+ "[editor_plugins]\n\nenabled=PackedStringArray(\"%splugin.cfg\")\n" % OLD,
		"scenes/main.tscn": "[gd_scene format=3]\r\n\r\n"
			+ "[ext_resource type=\"PackedScene\" uid=\"uid://xrt20000006\" "
			+ "path=\"%sstaging/gxdk_staging.tscn\" id=\"1\"]\r\n" % OLD
			+ "[ext_resource type=\"Script\" path=\"%sdebug/gxdk_free_camera.gd\" id=\"2\"]\r\n" % OLD
			+ "\r\n[node name=\"Main\" type=\"Node3D\"]\r\n",
		"scripts/player.gd": "extends Node\n\nconst Rig := preload(\"%s%s\")\n" % [
			OLD, "prefabs/gxdk_character_body_3d.tscn"],
		"shaders/fade.gdshader": "shader_type spatial;\n#include \"%sshaders/x.gdshaderinc\"\n" % OLD,
		"data/pose.tres": "[gd_resource type=\"Resource\" format=3]\n\n"
			+ "[ext_resource path=\"%sbody/poses/gxdk_fingers_grab.tres\" id=\"1\"]\n" % OLD,
		"export_presets.cfg": "[preset.0]\n\nexclude_filter=\"%s/*\"\n" % old_folder,
		"notes.txt": "Kit in %s\n" % OLD,
		".godot/global_script_class_cache.cfg": "path=\"%sgxdk.gd\"\n" % OLD,
		old_folder + "/plugin.cfg": "script=\"%splugin.gd\"\n" % OLD,
	}


# Files given as bytes: a C# script with a BOM (migrated), a Latin-1 script and a binary scene
# (both left untouched).
func _byte_files() -> Dictionary:
	var cs := PackedByteArray([0xEF, 0xBB, 0xBF])
	cs.append_array(("using Godot;\r\nclass Player { const string Rig = \"%s%s\"; }\r\n" % [OLD,
		"prefabs/gxdk_character_body_3d.tscn"]).to_utf8_buffer())
	var latin1 := "# caf".to_utf8_buffer()
	latin1.append(0xE9)
	latin1.append_array(("\nconst Kit := preload(\"%sgxdk.gd\")\n" % OLD).to_utf8_buffer())
	var scn := "RSRC".to_utf8_buffer()
	scn.append_array(PackedByteArray([0, 0, 0, 4, 0xFF, 0x80]))
	scn.append_array(("%sstaging/gxdk_staging.tscn" % OLD).to_utf8_buffer())
	scn.append_array(PackedByteArray([0, 0xC3]))
	return {
		"scripts/Player.cs": cs,
		"scripts/legacy.gd": latin1,
		"scenes/old.scn": scn,
	}


func _make_game() -> void:
	_remove(_game)
	var files := _files()
	for rel in files:
		_write(_game.path_join(rel), files[rel])
	var bytes := _byte_files()
	for rel in bytes:
		_write_bytes(_game.path_join(rel), bytes[rel])
	for name in ["gxdk_migrate_paths.gd", "gxdk_path_migration.gd"]:
		_write(_game.path_join("addons/gxdk_advance/tools").path_join(name),
			FileAccess.get_file_as_string(TOOLS + name))


func _snapshot() -> Dictionary:
	var out := {}
	for rel in _files():
		out[rel] = FileAccess.get_file_as_bytes(_game.path_join(rel)).get_string_from_utf8()
	for rel in _byte_files():
		out[rel] = FileAccess.get_file_as_bytes(_game.path_join(rel))
	return out


func _run(args: Array) -> Dictionary:
	var output := []
	var all := PackedStringArray(["--headless", "--path", _game,
		"-s", "res://addons/gxdk_advance/tools/gxdk_migrate_paths.gd", "--"])
	for arg in args:
		all.append(arg)
	var code := OS.execute(OS.get_executable_path(), all, output, true)
	return {"code": code, "output": "".join(output)}


# 2. Dry run: the report lists every file to change and nothing is written.
func _test_dry_run(before: Dictionary) -> void:
	var run := _run(["--dry-run"])
	var out: String = run["output"]
	if run["code"] != 1:
		_failures.append("dry run: exit code %d, not 1 (the Latin-1 script)" % run["code"])
	if not out.contains("Would change " + SUMMARY):
		_failures.append("dry run: unexpected report: %s" % out.right(600))
	for rel in CHANGED:
		if not out.contains("res://" + rel):
			_failures.append("dry run: %s is not listed" % rel)
	if _snapshot() != before:
		_failures.append("dry run: files were written")


# 3. Real run: res:// paths change, the rest stays; a second run finds nothing.
func _test_run(before: Dictionary) -> void:
	var run := _run([])
	var out: String = run["output"]
	print("run: exit code %d, report:\n%s" % [run["code"], _report(out)])
	if run["code"] != 1:
		_failures.append("run: exit code %d, not 1 (the Latin-1 script)" % run["code"])
	if not out.contains("Changed " + SUMMARY):
		_failures.append("run: unexpected report: %s" % out.right(600))
	var after := _snapshot()
	for rel in before:
		var expected: Variant = before[rel]
		if rel == "scripts/Player.cs":
			var text := (expected as PackedByteArray).slice(3).get_string_from_utf8()
			expected = PackedByteArray([0xEF, 0xBB, 0xBF])
			expected.append_array(text.replace(OLD, NEW).to_utf8_buffer())
		elif rel in CHANGED:
			expected = (expected as String).replace(OLD, NEW)
		if after[rel] != expected:
			_failures.append("run: %s is not as expected" % rel)
	if not out.contains("NOT MIGRATED: res://scripts/legacy.gd"):
		_failures.append("run: the Latin-1 script is not reported")
	if not out.contains("RE-SAVE IN THE EDITOR: res://scenes/old.scn"):
		_failures.append("run: the binary scene is not listed")
	var leftovers := _find_temp(_game)
	if not leftovers.is_empty():
		_failures.append("run: temporary files left: %s" % [leftovers])
	if not (after["scenes/main.tscn"] as String).contains("\r\n"):
		_failures.append("run: the CRLF line endings of main.tscn were lost")
	if not (after["project.godot"] as String).contains(
			"DesktopSimulator=\"*%sdebug/gxdk_desktop_simulator.gd\"" % NEW):
		_failures.append("run: the autoload was not migrated")
	if not out.contains("WARNING: addons/" + "godot-xr-development-kit/ is still in the game"):
		_failures.append("run: no warning about the old kit folder")
	if not out.contains("CHECK BY HAND: res://export_presets.cfg"):
		_failures.append("run: no warning about the bare mention in export_presets.cfg")
	if not out.contains("Reopen the project in the editor"):
		_failures.append("run: no reminder to reopen the editor")
	var again := _run([])
	if not (again["output"] as String).contains("Changed 0 paths in 0 files"):
		_failures.append("second run: it changes something again: %s" % [
			(again["output"] as String).right(300)])


# 4. An ext_resource with uid= finds the kit by UID even with the old path.
func _test_uid_resolution() -> void:
	var path := "user://old_paths_scene.tscn"
	var uid := ResourceUID.id_to_text(
		ResourceLoader.get_resource_uid(NEW + "staging/gxdk_staging.tscn"))
	_write(ProjectSettings.globalize_path(path), "[gd_scene format=3]\n\n"
		+ "[ext_resource type=\"PackedScene\" uid=\"%s\" " % uid
		+ "path=\"%sstaging/gxdk_staging.tscn\" id=\"1\"]\n\n" % OLD
		+ "[node name=\"Main\" type=\"Node3D\"]\n\n"
		+ "[node name=\"Staging\" parent=\".\" instance=ExtResource(\"1\")]\n")
	var scene := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if not scene:
		_failures.append("uid: a scene with the old path and its uid does not load")
	else:
		var node := scene.instantiate()
		var source: String = node.get_node("Staging").scene_file_path
		if source != NEW + "staging/gxdk_staging.tscn":
			_failures.append("uid: the old path resolves to '%s'" % source)
		node.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


# The tool's report lines, without Godot's own messages.
func _report(out: String) -> String:
	var lines := PackedStringArray()
	for line in out.split("\n"):
		for start in ["  res://", "Changed", "NOT MIGRATED", "RE-SAVE", "CHECK", "ERROR: could"]:
			if line.begins_with(start):
				lines.append(line)
				break
	return "\n".join(lines)


func _find_temp(full: String) -> PackedStringArray:
	var out := PackedStringArray()
	var dir := DirAccess.open(full)
	if not dir:
		return out
	dir.include_hidden = true
	for name in dir.get_directories():
		out.append_array(_find_temp(full.path_join(name)))
	for name in dir.get_files():
		if name.ends_with(".gxdk_migration_tmp"):
			out.append(full.path_join(name))
	return out


func _write_bytes(full: String, data: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute(full.get_base_dir())
	var file := FileAccess.open(full, FileAccess.WRITE)
	file.store_buffer(data)
	file.close()


func _write(full: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(full.get_base_dir())
	var file := FileAccess.open(full, FileAccess.WRITE)
	file.store_buffer(text.to_utf8_buffer())
	file.close()


func _remove(full: String) -> void:
	var dir := DirAccess.open(full)
	if not dir:
		return
	dir.include_hidden = true
	for name in dir.get_directories():
		_remove(full.path_join(name))
	for name in dir.get_files():
		dir.remove(name)
	DirAccess.remove_absolute(full)
