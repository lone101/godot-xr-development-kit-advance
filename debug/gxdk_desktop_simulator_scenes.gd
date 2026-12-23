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

# When GXDKDesktopSimulator activates: the command line, a running XR interface, and the scenes
# that keep it off by their path (fork issue #103). Not a class of its own: the simulator preloads
# it (GXDKDesktopSimulator.Scenes), which keeps its own script shorter.


# The activation the command line asks for, or [param default].
static func requested_activation(default: int) -> int:
	var args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	if GXDKDesktopSimulator.ARG_DISABLE in args:
		return GXDKDesktopSimulator.Activation.NEVER
	if GXDKDesktopSimulator.ARG_FORCE in args:
		return GXDKDesktopSimulator.Activation.ALWAYS
	return default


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


# True if the scene at [param path] keeps the simulator off: it starts with one of
# [param prefixes], or [param filter] (if valid) returns false for it.
static func path_disabled(path: String, prefixes: PackedStringArray, filter: Callable) -> bool:
	for prefix in prefixes:
		if not prefix.is_empty() and path.begins_with(prefix):
			return true
	return filter.is_valid() and not bool(filter.call(path))
