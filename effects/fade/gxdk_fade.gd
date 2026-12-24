#-------------------------------------------------------------------------------
# gxdk_fade.gd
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
class_name GXDKEffectFade
extends Node3D

## GXDK Fade effect
##
## The fade effect can be used to black out the screen and show a message
## to the player.
## This can be used for transitions or to block the view of the user.
## GXDK Advance (P61): it covers the view wherever the node is. Under the camera (the usual
## place) the message faces the node's forward; elsewhere (under a stage's root, for example) it
## faces the viewport's current camera.

#region Export variables
## Fade to black, 0.0 is visible, 1.0 is black.
@export_range(0.0, 1.0, 0.05) var fade : float = 0.0:
	set(value):
		fade = value
		if is_inside_tree():
			_update_fade()

## Message to show when we've faded to black.
@export_multiline var message : String = "":
	set(value):
		message = value
		if is_inside_tree():
			_update_message()
			_update_fade()

## Distance to player to position the message.
@export_range(0.1, 10.0, 0.1) var message_distance = 1.0:
	set(value):
		message_distance = value
		if is_inside_tree():
			_update_message_distance()
#endregion

## Render layers for the fade effect.
@export_flags_3d_render var layers = 2:
	set(value):
		layers = value
		if is_inside_tree():
			_update_layers()

## GXDK Advance (P49): fade to the real world (passthrough) instead of black. While faded it
## turns passthrough on if it was off (and off again after); where passthrough is not supported
## (the desktop, a headset without it) it fades to black.
@export var passthrough : bool = false:
	set(value):
		passthrough = value
		if is_inside_tree():
			_update_fade()

## GXDK Advance (P49): direction (world space) an arrow under the message points at while faded,
## turned as the message sees it: away from the player is up, behind is down.
## [constant Vector3.ZERO] hides the arrow.
var arrow_direction : Vector3 = Vector3.ZERO:
	set(value):
		var had_arrow : bool = arrow_direction != Vector3.ZERO
		arrow_direction = value
		if is_inside_tree() and had_arrow != (value != Vector3.ZERO):
			_update_fade()
#endregion

#region Private variables
var _screen_quad : MeshInstance3D
var _screen_material : ShaderMaterial
var _message : Label3D

# GXDK Advance (P49): passthrough fade and arrow.
var _passthrough_material : ShaderMaterial
var _passthrough_interface : XRInterface
var _passthrough_tried : bool = false
var _arrow : MeshInstance3D
var _arrow_outline : MeshInstance3D
var _arrow_material : StandardMaterial3D
var _arrow_outline_material : StandardMaterial3D

# GXDK Advance (P61): the message was hidden last frame (placed at once when it shows again away
# from the camera).
var _message_was_hidden : bool = true
#endregion

#region Private functions
# Update our fade
func _update_fade():
	if not _screen_quad or not _message:
		return

	# GXDK Advance (P49): the real world behind the fade, and the arrow.
	_update_passthrough()
	var show_arrow : bool = fade > 0.0 and arrow_direction != Vector3.ZERO
	_arrow.visible = show_arrow
	if show_arrow:
		_arrow_material.albedo_color.a = fade
		_arrow_outline_material.albedo_color.a = fade

	if fade == 0.0:
		_screen_quad.visible = false
		_message.visible = false
	else:
		_screen_quad.visible = true
		_message.visible = not message.is_empty() or show_arrow
		if _message.visible:
			_message.modulate = Color(1.0, 1.0, 1.0, fade)
			_message.outline_modulate = Color(0.0, 0.0, 0.0, fade)

			set_process(true)

		if _screen_material:
			_screen_material.set_shader_parameter("alpha", fade)
		# GXDK Advance (P49)
		if _passthrough_material:
			_passthrough_material.set_shader_parameter("alpha", fade)


# GXDK Advance (P49): with passthrough asked for and the screen faded, draw the fade as a cut to
# the real world. Passthrough is turned on (once per fade) if the viewport is not already
# transparent; without it the cut would be black, so the black fade stays.
func _update_passthrough() -> void:
	var wanted : bool = passthrough and fade > 0.0 and not Engine.is_editor_hint()
	var viewport : Viewport = get_viewport()
	if wanted and not _passthrough_tried and viewport and not viewport.transparent_bg:
		_passthrough_tried = true
		var xr_interface : XRInterface = XRServer.primary_interface
		if GXDKPassthrough.set_enabled(xr_interface, viewport, true):
			_passthrough_interface = xr_interface
	elif not wanted:
		_passthrough_tried = false
		_restore_passthrough()

	var cut : bool = wanted and viewport and viewport.transparent_bg
	var material : ShaderMaterial = _passthrough_material if cut else _screen_material
	if _screen_quad.material_override != material:
		_screen_quad.material_override = material


# GXDK Advance (P49): turns off the passthrough this effect turned on.
func _restore_passthrough() -> void:
	if _passthrough_interface:
		GXDKPassthrough.set_enabled(_passthrough_interface, get_viewport(), false)
		_passthrough_interface = null


# GXDK Advance (P49): arrow pointing up (+Y), centred on its origin, flat on XY. [param grow]
# widens it, for its outline.
static func _make_arrow_mesh(grow : float) -> ArrayMesh:
	var shaft : float = 0.012 + grow
	var head : float = 0.035 + grow * 2.0
	var bottom : float = -0.04 - grow
	var base : float = 0.005 - grow
	var tip : float = 0.045 + grow * 2.0
	var vertices := PackedVector3Array([
		Vector3(-shaft, bottom, 0.0), Vector3(shaft, bottom, 0.0), Vector3(shaft, base, 0.0),
		Vector3(-shaft, bottom, 0.0), Vector3(shaft, base, 0.0), Vector3(-shaft, base, 0.0),
		Vector3(-head, base, 0.0), Vector3(head, base, 0.0), Vector3(0.0, tip, 0.0)])
	var arrays : Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


# GXDK Advance (P49): unshaded material drawn over everything, like the message.
static func _make_arrow_material(color : Color, priority : int) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = true
	material.disable_fog = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = color
	material.render_priority = priority
	return material


# Set our fade message.
func _update_message():
	if _message:
		_message.text = message
		# GXDK Advance (P49): the arrow goes under the message's last line.
		if _arrow:
			var lines : int = message.count("\n") + 1 if not message.is_empty() else 0
			var line_height : float = _message.font_size * _message.pixel_size * 1.25
			_arrow.position = Vector3(0.0, -0.5 * lines * line_height - 0.06, 0.0)


# Update the distance at which we display our fade message.
func _update_message_distance():
	if _message:
		_message.transform.origin.z = -message_distance


func _update_layers():
	if _screen_quad:
		_screen_quad.layers = layers
	if _message:
		_message.layers = layers
	# GXDK Advance (P49)
	if _arrow:
		_arrow.layers = layers
		_arrow_outline.layers = layers


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	# Create our full screen mesh
	var mesh = QuadMesh.new()
	mesh.size = Vector2(2.0, 2.0)
	_screen_material = ShaderMaterial.new()
	_screen_material.shader = load("res://addons/gxdk_advance/effects/fade/gxdk_fade.gdshader")
	_screen_material.render_priority = 50
	_screen_quad = MeshInstance3D.new()
	_screen_quad.mesh = mesh
	_screen_quad.material_override = _screen_material
	_screen_quad.transform.origin = Vector3(0.0, 0.0, -0.5)
	# GXDK Advance (P61): drawn over the whole screen by its shader, so never culled by where the
	# node is (like GXDKComfortVignette's quad).
	_screen_quad.extra_cull_margin = 16384.0
	_screen_quad.visible = false
	add_child(_screen_quad, false, Node.INTERNAL_MODE_BACK)

	# Create our message label
	_message = Label3D.new()
	_message.pixel_size = 0.0015
	_message.no_depth_test = true
	_message.render_priority = 52
	_message.outline_render_priority = 51
	_message.visible = false
	add_child(_message, false, Node.INTERNAL_MODE_BACK)

	# GXDK Advance (P49): the passthrough fade, and the arrow with its outline under the message.
	_passthrough_material = ShaderMaterial.new()
	_passthrough_material.shader = load("res://addons/gxdk_advance/effects/fade/gxdk_fade_passthrough.gdshader")
	_passthrough_material.render_priority = 50
	_arrow_material = _make_arrow_material(Color.WHITE, 54)
	_arrow_outline_material = _make_arrow_material(Color.BLACK, 53)
	_arrow = MeshInstance3D.new()
	_arrow.mesh = _make_arrow_mesh(0.0)
	_arrow.material_override = _arrow_material
	_arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arrow.visible = false
	_message.add_child(_arrow, false, Node.INTERNAL_MODE_BACK)
	_arrow_outline = MeshInstance3D.new()
	_arrow_outline.mesh = _make_arrow_mesh(0.004)
	_arrow_outline.material_override = _arrow_outline_material
	_arrow_outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arrow.add_child(_arrow_outline, false, Node.INTERNAL_MODE_BACK)

	_update_message()
	_update_message_distance()
	_update_fade()
	_update_layers()

	if not Engine.is_editor_hint():
		var t : Transform3D = _message.global_transform
		_message.top_level = true
		_message.transform = t


func _process(delta):
	# Don't run this in the editor
	if Engine.is_editor_hint():
		set_process(false)
		return

	if not _message.visible:
		_message_was_hidden = true
		set_process(false)
		return

	# GXDK Advance (P61): in front of the camera that sees it when the node is not under one.
	var view : Node3D = _view_node()
	var t : Transform3D = view.global_transform
	var forward : Vector3 = -t.basis.z
	# GXDK Advance (P50): flat on the player's up (the XR origin's), so a rolled or upside-down
	# player sees the message straight.
	var origin := GXDK.get_xr_origin(view)
	var up : Vector3 = origin.global_basis.y.normalized() if origin else Vector3.UP
	forward -= up * up.dot(forward)
	forward = forward.normalized()

	t.origin += forward * message_distance
	t = t.looking_at(t.origin + forward, up)

	# GXDK Advance (P61): away from the camera it shows where it should at once.
	if _message_was_hidden and view != self:
		_message.transform = t
	_message_was_hidden = false
	_message.transform.basis = _message.transform.basis.slerp(t.basis, delta)
	_message.transform.origin = _message.transform.origin.lerp(t.origin, delta)

	# GXDK Advance (P49): turn the arrow, flat on the message, towards arrow_direction.
	if _arrow.visible:
		var local : Vector3 = _message.global_basis.inverse() * arrow_direction
		_arrow.rotation = Vector3(0.0, 0.0, atan2(-local.x, -local.z))


# GXDK Advance (P61): the node the message faces: this one under a camera, otherwise the
# viewport's current camera (this one if there is none).
func _view_node() -> Node3D:
	var node : Node = self
	while node:
		if node is Camera3D:
			return self
		node = node.get_parent()
	var camera : Camera3D = get_viewport().get_camera_3d() if get_viewport() else null
	return camera if camera else self


# GXDK Advance (P49): give back the passthrough state this effect changed.
func _exit_tree() -> void:
	_passthrough_tried = false
	_restore_passthrough()
#endregion
