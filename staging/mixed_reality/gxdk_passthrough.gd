#-------------------------------------------------------------------------------
# gxdk_passthrough.gd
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

class_name GXDKPassthrough
extends Object


## GXDK passthrough helpers
##
## Static functions to show the real world behind the scene (passthrough) on
## the devices that support it, such as the Meta Quest. Passthrough is an
## environment blend mode of the [XRInterface]: [code]ALPHA_BLEND[/code] (or
## [code]ADDITIVE[/code] on see-through displays) instead of
## [code]OPAQUE[/code], with a viewport that renders a transparent background.
## [br][br]
## [GXDKStartXR] uses them through [member GXDKStartXR.enable_passthrough], and
## [GXDKStaging] through [member GXDKStaging.start_in_passthrough]. On the
## Meta Quest the passthrough blend mode is only offered when the passthrough
## extension of the vendors plugin is enabled in the project settings.


#region Public functions
## Returns the blend mode that shows the real world on [param xr_interface]
## ([code]XR_ENV_BLEND_MODE_ALPHA_BLEND[/code] if offered, then
## [code]XR_ENV_BLEND_MODE_ADDITIVE[/code]), or -1 if it offers none or is not
## initialized.
static func get_passthrough_blend_mode(xr_interface : XRInterface) -> int:
	# The interface's functions are called by name, so a scripted interface
	# (a test fake) can provide them.
	if not xr_interface or not xr_interface.call(&"is_initialized"):
		return -1

	var modes : Array = xr_interface.call(&"get_supported_environment_blend_modes")
	if XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND in modes:
		return XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND
	if XRInterface.XR_ENV_BLEND_MODE_ADDITIVE in modes:
		return XRInterface.XR_ENV_BLEND_MODE_ADDITIVE
	return -1


## Returns true if [param xr_interface] can show the real world behind the scene.
static func is_supported(xr_interface : XRInterface) -> bool:
	return get_passthrough_blend_mode(xr_interface) >= 0


## Turns passthrough on or off on [param xr_interface], and the transparent
## background of [param viewport] with it. Returns true if passthrough is on
## afterwards (false when turning it off or when it is not supported).
static func set_enabled(xr_interface : XRInterface, viewport : Viewport, enabled : bool) -> bool:
	if enabled:
		var mode := get_passthrough_blend_mode(xr_interface)
		if mode < 0 or not xr_interface.call(&"set_environment_blend_mode", mode):
			return false
		if viewport:
			viewport.transparent_bg = true
		return true

	if xr_interface and xr_interface.call(&"is_initialized"):
		xr_interface.call(&"set_environment_blend_mode", XRInterface.XR_ENV_BLEND_MODE_OPAQUE)
	if viewport:
		viewport.transparent_bg = false
	return false


## Returns a copy of [param environment] with a transparent background, so the
## real world shows behind the scene. A sky that lit the scene keeps lighting
## it (ambient and reflections switch to the sky). With a null
## [param environment] it returns a new transparent [Environment].
static func make_transparent_environment(environment : Environment) -> Environment:
	var result : Environment = environment.duplicate() if environment else Environment.new()
	if result.background_mode == Environment.BG_SKY and result.sky:
		if result.ambient_light_source == Environment.AMBIENT_SOURCE_BG:
			result.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		if result.reflected_light_source == Environment.REFLECTION_SOURCE_BG:
			result.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	result.background_mode = Environment.BG_COLOR
	result.background_color = Color(0.0, 0.0, 0.0, 0.0)
	return result
#endregion
