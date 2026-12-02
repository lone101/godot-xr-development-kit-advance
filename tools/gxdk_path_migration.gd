#-------------------------------------------------------------------------------
# gxdk_path_migration.gd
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
extends RefCounted

## Moves a game's paths from the original GXDK's folder to GXDK Advance's (KIT-29).
##
## Up to 1.0.0-dev3-advance.6 the kit was installed in upstream's folder
## ([code]addons/[/code] + [code]godot-xr-development-kit/[/code]); since advance.7 it is
## [code]addons/gxdk_advance/[/code]. [method migrate] rewrites the old [code]res://[/code] prefix
## in the game's own text files ([code].tscn[/code], [code].tres[/code], [code].gd[/code],
## shaders, [code].cfg[/code] and [code]project.godot[/code] with its autoloads and enabled
## plugins), skipping hidden folders such as [code].godot/[/code] and both kit folders.
## [br]Used by [code]gxdk_migrate_paths.gd[/code] (command line) and by the plugin's
## "Project > Tools" entry ([method open_editor_dialog]). No [code]class_name[/code]: it has to run
## in a game whose class cache still points to the old folder.

## The original GXDK's folder (split so that the fork's rewrite script leaves it alone).
const OLD_FOLDER := "addons/" + "godot-xr-development-kit"

## GXDK Advance's folder since 1.0.0-dev3-advance.7.
const NEW_FOLDER := "addons/gxdk_advance"

## Text files that can hold a [code]res://[/code] path of the kit.
const EXTENSIONS: PackedStringArray = [
	"tscn", "tres", "gd", "gdshader", "gdshaderinc", "cfg", "godot",
]

## Text shown in the editor's "Project > Tools" menu.
const MENU_NAME := "GXDK Advance: Migrate Paths from GXDK..."


## Scans (and with [param dry_run] off, rewrites) the game's files under [param root_dir], an
## absolute folder (the project's root). Returns a [Dictionary] with:
## [br]- [code]files[/code]: [Array] of [code]{"path": "res://...", "count": int}[/code], the
## files that change and how many paths each one has;
## [br]- [code]manual[/code]: [PackedStringArray] of files that still name the old folder
## without [code]res://[/code] (tools, export presets): check them by hand;
## [br]- [code]errors[/code]: [PackedStringArray] of files that could not be written;
## [br]- [code]old_folder_exists[/code]: whether the old kit folder is still in the game.
static func migrate(root_dir: String, dry_run: bool) -> Dictionary:
	var files: Array = []
	var manual := PackedStringArray()
	var errors := PackedStringArray()
	var paths := PackedStringArray()
	_collect(root_dir, "", paths)
	paths.sort()
	var old_res := "res://" + OLD_FOLDER
	var new_res := "res://" + NEW_FOLDER
	for rel in paths:
		var full := root_dir.path_join(rel)
		var text := FileAccess.get_file_as_bytes(full).get_string_from_utf8()
		if not text.contains(OLD_FOLDER):
			continue
		var count := text.count(old_res + "/") + text.count(old_res + "\"")
		var new_text := text.replace(old_res + "/", new_res + "/").replace(
			old_res + "\"", new_res + "\"")
		if new_text.contains(OLD_FOLDER):
			manual.append("res://" + rel)
		if count == 0:
			continue
		files.append({"path": "res://" + rel, "count": count})
		if dry_run:
			continue
		var file := FileAccess.open(full, FileAccess.WRITE)
		if not file:
			errors.append("res://" + rel)
			continue
		file.store_buffer(new_text.to_utf8_buffer())
		file.close()
	return {
		"files": files,
		"manual": manual,
		"errors": errors,
		"old_folder_exists": DirAccess.dir_exists_absolute(root_dir.path_join(OLD_FOLDER)),
	}


## A plain-text report of a [method migrate] result.
static func format_report(result: Dictionary, dry_run: bool) -> String:
	var lines := PackedStringArray()
	var files: Array = result["files"]
	var total := 0
	for entry in files:
		total += entry["count"]
		lines.append("  %s (%d)" % [entry["path"], entry["count"]])
	var verb := "Would change" if dry_run else "Changed"
	lines.insert(0, "%s %d paths in %d files: res://%s/ -> res://%s/" % [
		verb, total, files.size(), OLD_FOLDER, NEW_FOLDER])
	for path in result["errors"]:
		lines.append("ERROR: could not write %s" % path)
	for path in result["manual"]:
		lines.append("CHECK BY HAND: %s still names %s without res://" % [path, OLD_FOLDER])
	if result["old_folder_exists"]:
		lines.append("WARNING: %s/ is still in the game. Delete it: it declares the same " % [
			OLD_FOLDER] + "GXDK* classes as %s/, and both cannot be loaded." % NEW_FOLDER)
	if dry_run:
		if not files.is_empty():
			lines.append("Nothing was written (dry run). Run it again without --dry-run.")
	elif not files.is_empty():
		lines.append("Done. Reopen the project in the editor (with .godot/ deleted if it shows " +
			"old paths) and enable \"GXDK Advance\" in Project Settings > Plugins if it is off.")
	return "\n".join(lines)


## Editor entry ("Project > Tools"): shows what would change, rewrites it when confirmed, also
## in the project settings held in memory, and offers to restart the editor.
static func open_editor_dialog() -> void:
	if not Engine.is_editor_hint():
		return
	var root_dir := ProjectSettings.globalize_path("res://")
	var preview := migrate(root_dir, true)
	var report := format_report(preview, true)
	if (preview["files"] as Array).is_empty():
		_popup(AcceptDialog.new(), "Nothing to migrate.\n" + report, Callable())
		return
	var confirm := ConfirmationDialog.new()
	confirm.ok_button_text = "Migrate"
	_popup(confirm, report + "\n\nSave your work first: after migrating, the editor restarts " +
		"without saving the open scenes, so they do not write the old paths back.",
		func(): _apply_in_editor(root_dir))


static func _apply_in_editor(root_dir: String) -> void:
	var result := migrate(root_dir, false)
	_sync_project_settings()
	var done := ConfirmationDialog.new()
	done.ok_button_text = "Restart Now"
	_popup(done, format_report(result, false) + "\n\nRestart the editor to reload everything.",
		func(): EditorInterface.restart_editor(false))


# The editor keeps project.godot in memory and may save it again: rewrite it there too.
static func _sync_project_settings() -> void:
	var old_res := "res://" + OLD_FOLDER
	var new_res := "res://" + NEW_FOLDER
	var changed := false
	for property in ProjectSettings.get_property_list():
		var setting: String = property["name"]
		var value = ProjectSettings.get_setting(setting)
		if (value is String or value is PackedStringArray) and str(value).contains(old_res):
			if value is String:
				value = value.replace(old_res, new_res)
			else:
				var values := PackedStringArray()
				for item in value:
					values.append(item.replace(old_res, new_res))
				value = values
			ProjectSettings.set_setting(setting, value)
			changed = true
	if changed:
		ProjectSettings.save()


static func _popup(dialog: AcceptDialog, text: String, on_ok: Callable) -> void:
	dialog.title = "GXDK Advance: Migrate Paths"
	dialog.dialog_text = text
	dialog.dialog_autowrap = true
	if on_ok.is_valid():
		dialog.confirmed.connect(on_ok)
	dialog.visibility_changed.connect(func():
		if not dialog.visible:
			dialog.queue_free())
	EditorInterface.popup_dialog_centered(dialog, Vector2i(720, 0))


# Text files under root_dir/rel, without hidden folders (.godot, .git) or the kit's folders.
static func _collect(root_dir: String, rel: String, out: PackedStringArray) -> void:
	var dir := DirAccess.open(root_dir.path_join(rel))
	if not dir:
		return
	for name in dir.get_directories():
		var child := rel.path_join(name) if not rel.is_empty() else name
		if name.begins_with(".") or child == OLD_FOLDER or child == NEW_FOLDER:
			continue
		_collect(root_dir, child, out)
	for name in dir.get_files():
		if name.get_extension().to_lower() in EXTENSIONS:
			out.append(rel.path_join(name) if not rel.is_empty() else name)
