#-------------------------------------------------------------------------------
# gxdk_migrate_paths.gd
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

extends SceneTree

## Command line of the GXDK path migration (KIT-29): rewrites a game's paths from the original
## GXDK's folder to [code]addons/gxdk_advance/[/code]. With the editor closed, from the game's
## root:
## [codeblock]
## godot --headless --path . -s res://addons/gxdk_advance/tools/gxdk_migrate_paths.gd -- --dry-run
## godot --headless --path . -s res://addons/gxdk_advance/tools/gxdk_migrate_paths.gd
## [/codeblock]
## [code]--dry-run[/code] only lists what would change. Exit code 0, or 1 if a file could not be
## written or a text file that names the old folder is not valid UTF-8 (it is left untouched).
## Errors about the old folder after the report are expected: the game's
## [code]project.godot[/code] still names it until it is migrated.

const Migration := preload("gxdk_path_migration.gd")


func _init() -> void:
	var dry_run := OS.get_cmdline_user_args().has("--dry-run")
	var result := Migration.migrate(ProjectSettings.globalize_path("res://"), dry_run)
	print("GXDK path migration%s" % (" (dry run)" if dry_run else ""))
	print(Migration.format_report(result, dry_run))
	var failed := not (result["errors"] as PackedStringArray).is_empty() \
			or not (result["not_utf8"] as PackedStringArray).is_empty()
	quit(1 if failed else 0)
