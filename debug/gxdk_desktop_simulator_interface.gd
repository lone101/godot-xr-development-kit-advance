#-------------------------------------------------------------------------------
# gxdk_desktop_simulator_interface.gd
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

extends XRInterfaceExtension

# Tracking-only XR interface of GXDKDesktopSimulator (not a class of its own; the simulator
# registers it while active, never as the primary interface).
#
# Since Godot 4.8 a current XRCamera3D asks XRServer.get_camera_projections() for its tracker every
# frame and renders with them; the server asks the primary interface (OpenXR) first and then every
# other initialised one. Without an answer the camera logs "p_projections.is_empty()" every frame
# and ignores its fov. This one answers for the "head" tracker the simulator publishes with the
# perspective a plain Camera3D would use, so it never replaces a headset's projections.

## Its name in the XRServer ([constant GXDKDesktopSimulator.INTERFACE_NAME]).
const NAME := "GXDKDesktopSimulator"
const HEAD := &"head"

var _simulator: Node
var _initialized := false


func _init(simulator: Node = null) -> void:
	_simulator = simulator


func _get_name() -> StringName:
	return StringName(NAME)


func _get_capabilities() -> int:
	return XRInterface.XR_NONE


func _is_initialized() -> bool:
	return _initialized


func _initialize() -> bool:
	_initialized = true
	return true


func _uninitialize() -> void:
	_initialized = false


func _get_tracking_status() -> XRInterface.TrackingStatus:
	return XRInterface.XR_NORMAL_TRACKING


# One view, with the current camera's fov and keep_aspect.
func _get_camera_projections(tracker_name: StringName, aspect: float, z_near: float,
		z_far: float) -> Array[Projection]:
	if tracker_name != HEAD or not is_instance_valid(_simulator) or not _simulator.is_inside_tree():
		return []
	var fov := 75.0
	var flip := false
	var cam := _simulator.get_viewport().get_camera_3d()
	if cam:
		fov = cam.fov
		flip = cam.keep_aspect == Camera3D.KEEP_WIDTH
	return [Projection.create_perspective(fov, aspect, z_near, z_far, flip)]
