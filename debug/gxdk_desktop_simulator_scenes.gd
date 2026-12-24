#-------------------------------------------------------------------------------
# gxdk_desktop_simulator_scenes.gd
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

extends RefCounted

# When GXDKDesktopSimulator activates: a running XR interface, and the scenes that keep it off by
# their path (fork issue #103). Not a class of its own: the simulator preloads it
# (GXDKDesktopSimulator.Scenes), which keeps its own script shorter. It does not name the
# simulator's class (a preload cycle stalls the editor's threaded load).


# True if an XR interface is initialised.
static func xr_running() -> bool:
	var openxr := XRServer.find_interface("OpenXR")
	if openxr and openxr.is_initialized():
		return true
	var primary := XRServer.primary_interface
	return primary != null and primary.is_initialized()


# Path of the scene the game starts with, known before it is in the tree: the scene given on the
# command line, or the project's main scene.
static func starting_scene_path() -> String:
	for arg in OS.get_cmdline_args():
		if arg.ends_with(".tscn") or arg.ends_with(".scn"):
			return arg if arg.begins_with("res://") or not arg.is_relative_path() \
				else "res://" + arg
	var main: String = ProjectSettings.get_setting("application/run/main_scene", "")
	if main.begins_with("uid://"):
		main = ResourceUID.uid_to_path(main)
	return main


# Why [param scene] keeps the simulator off, "" if it does not: its root marked with
# [param mark] (metadata or group), a prefix of its path in [param prefixes], or [param filter]
# (if valid) returning false for its path. Null is the starting scene, known by its path only.
static func off_reason(scene: Node, mark: StringName, prefixes: PackedStringArray,
		filter: Callable) -> String:
	if marked(scene, mark):
		return String(mark)
	var path := scene.scene_file_path if scene else starting_scene_path()
	for prefix in prefixes:
		if not prefix.is_empty() and path.begins_with(prefix):
			return "disabled_path_prefixes: %s" % prefix
	if filter.is_valid() and not bool(filter.call(path)):
		return "activation_filter"
	return ""


# True if the root [param scene] has [param mark] set to true as metadata, or is in that group.
static func marked(scene: Node, mark: StringName) -> bool:
	return scene != null and (scene.is_in_group(mark) or bool(scene.get_meta(mark, false)))


# True if the scene at [param path] keeps the simulator off: it starts with one of
# [param prefixes], or [param filter] (if valid) returns false for it.
static func path_disabled(path: String, prefixes: PackedStringArray, filter: Callable) -> bool:
	for prefix in prefixes:
		if not prefix.is_empty() and path.begins_with(prefix):
			return true
	return filter.is_valid() and not bool(filter.call(path))
