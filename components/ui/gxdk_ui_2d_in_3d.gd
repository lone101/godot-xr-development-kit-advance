#-------------------------------------------------------------------------------
# gxdk_ui_2d_in_3d.gd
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
class_name GXDKUI2Din3D
extends Node3D

# GXDK Advance (P46): one Shader per generated code, shared by every panel with the same settings,
# so each variant compiles once.
static var _shaders: Dictionary = {}

#region Export variables
## Size of our display
@export var display_size: Vector2 = Vector2(2.0, 1.0):
	set(value):
		display_size = value
		if is_inside_tree():
			_update_display_size()

## Viewports whose content we display
@export var display_viewport: Viewport:
	set(value):
		# GXDK Advance (P46): follow the viewport's size with its signal instead of every frame.
		if is_instance_valid(display_viewport) \
				and display_viewport.size_changed.is_connected(_on_display_viewport_size_changed):
			display_viewport.size_changed.disconnect(_on_display_viewport_size_changed)
		display_viewport = value
		if display_viewport:
			display_viewport.size_changed.connect(_on_display_viewport_size_changed)
		_update_processing()
		if _area:
			_area.display_viewport = display_viewport
		if is_inside_tree():
			if display_viewport and display_viewport.transparent_bg != _transparent_bg:
				_update_material()
			else:
				_set_shader_parameters()

## Set a rectangle within our viewport that we show.
## If not set, we show the entire viewport. 
@export var display_subrect: Rect2i = Rect2i():
	set(value):
		display_subrect = value
		if is_inside_tree():
			_update_area()
			_set_shader_parameters()

## Do not apply lighting to our display
@export var unshaded: bool = true:
	set(value):
		unshaded = value
		if is_inside_tree():
			_update_material()

## Do we use linear filtering displaying the viewport?
@export var linear_filtering: bool = true:
	set(value):
		linear_filtering = value
		if is_inside_tree():
			_update_material()

## Custom material to use
@export var custom_material: Material:
	set(value):
		custom_material = value
		_update_processing()

		if is_inside_tree():
			_update_area()
			_update_material()

## Draw the display over everything: without a depth test, in the transparent pass, so it shows
## even behind a wall. Meant for short-lived menus: it breaks the stereo depth cues and can be
## uncomfortable when something is in front, so place the panel closer than the geometry when
## possible. Has no effect with [member custom_material]. GXDK Advance (P40).
@export var always_on_top: bool = false:
	set(value):
		always_on_top = value
		if is_inside_tree():
			_update_material()

## Order of the display among transparent materials: a higher value is drawn later, on top. Give
## a [GXDKPointer] over an [member always_on_top] panel a higher
## [member GXDKPointer.laser_render_priority]. Has no effect with [member custom_material].
## GXDK Advance (P40).
@export_range(-128, 127) var render_priority: int = 0:
	set(value):
		render_priority = value
		if _material:
			_material.render_priority = render_priority
#endregion


#region Private variables
var _area: Area3D
var _collision: CollisionShape3D
var _collision_box: BoxShape3D
var _material: ShaderMaterial
var _display: MeshInstance3D
var _transparent_bg: bool = false
var _viewport_size: Vector2i = Vector2i(0, 0)
#endregion


#region Private functions
func _update_area():
	if _area:
		if not custom_material:
			_area.display_subrect = display_subrect
		else:
			_area.display_subrect = Rect2i()


func _update_display_size():
	if _area:
		_area.display_size = display_size
	if _collision_box:
		# Non-uniform scales don't work here however there is no problem in modifying the shape
		_collision_box.size = Vector3(display_size.x, display_size.y, 0.01)
	if _display:
		# But for our mesh we do scale to prevent having to sent a new mesh to the GPU
		_display.scale = Vector3(display_size.x, display_size.y, 1.0)


func _update_material():
	if custom_material:
		_display.material_override = custom_material
	else:
		if not _material:
			_material = ShaderMaterial.new()

		# TODO: Generating shader code like this risks compilation during runtime,
		# and prevents the shader baker being usable.
		# We'll come up with something better, likely precompiling some variants,
		# but for now this will suffice for a v1 release.
		# Use a custom material is this does become a problem for now.

		var render_modes = ""
		if unshaded:
			render_modes = "unshaded"
		# GXDK Advance (P40): no depth test, and ALPHA below puts it in the transparent pass.
		if always_on_top:
			render_modes += (", " if not render_modes.is_empty() else "") + "depth_test_disabled"

		var new_code = "shader_type spatial;\n"
		if not render_modes.is_empty():
			new_code += "render_mode " + render_modes + ";\n"
		new_code += "\n"
		new_code += "uniform sampler2D albedo_texture: source_color" + (", filter_linear" if linear_filtering else ", filter_nearest") + ";\n"
		new_code += "uniform vec2 uv_offset = vec2(0.0);\n"
		new_code += "uniform vec2 uv_scale = vec2(1.0);\n"
		new_code += "\n"
		new_code += "void vertex() {\n"
		new_code += "	UV = UV * uv_scale + uv_offset;\n"
		new_code += "}\n"
		new_code += "\n"
		new_code += "void fragment() {\n"
		new_code += "	vec4 color = texture(albedo_texture, UV);\n"
		new_code += "	ALBEDO = color.rgb;\n"
		if display_viewport and display_viewport.transparent_bg:
			_transparent_bg = true
			new_code += "	ALPHA = color.a;\n"
		else:
			_transparent_bg = false
			if always_on_top:
				new_code += "	ALPHA = 1.0;\n"
		new_code += "}\n"

		# GXDK Advance (P46): the shared Shader with this code (upstream kept one per panel).
		var shader: Shader = _shaders.get(new_code)
		if not shader:
			shader = Shader.new()
			shader.code = new_code
			_shaders[new_code] = shader
		if _material.shader != shader:
			_material.shader = shader
		_material.render_priority = render_priority

		_set_shader_parameters()

		_display.material_override = _material


func _set_shader_parameters():
	if display_viewport and _material != null:
		_material.set_shader_parameter("albedo_texture", display_viewport.get_texture())

		_viewport_size = display_viewport.size
		if display_subrect == Rect2i(0, 0, 0, 0):
			_material.set_shader_parameter("uv_offset", Vector2(0.0, 0.0))
			_material.set_shader_parameter("uv_scale", Vector2(1.0, 1.0))
		else:
			_material.set_shader_parameter("uv_offset", Vector2(display_subrect.position) / Vector2(_viewport_size))
			_material.set_shader_parameter("uv_scale", Vector2(display_subrect.size) / Vector2(_viewport_size))
	elif _material != null:
		_material.set_shader_parameter("albedo_texture", null)


# Update our properties
func _validate_property(property) -> void:
	# If we have a custom material, we don't set a number of properties.
	if custom_material and property.name in [ "display_viewport", "unshaded", "linear_filtering", "always_on_top", "render_priority" ]:
		property.usage = PROPERTY_USAGE_NO_EDITOR


# Called when the node enters the scene tree for the first time.
func _ready():
	_area = Area3D.new()
	_area.set_script(load("res://addons/gxdk_advance/components/ui/gxdk_ui_2d_in_3d_area.gd"))
	add_child(_area, false, Node.INTERNAL_MODE_BACK)
	_area.display_viewport = display_viewport

	_collision_box = BoxShape3D.new()
	_collision = CollisionShape3D.new()
	_collision.shape = _collision_box
	_area.add_child(_collision, false, Node.INTERNAL_MODE_BACK)

	_display = MeshInstance3D.new()
	_display.mesh = QuadMesh.new() # default quadmesh is perfect, 1x1 panel size!
	add_child(_display, false, Node.INTERNAL_MODE_BACK)

	_update_area()
	_update_display_size()
	_update_material()
	# GXDK Advance (P46): Godot turns processing on at ready because there is a _process().
	_update_processing()


func _process(delta):
	# A custom material has nothing to keep in sync with the viewport.
	# GXDK Advance (P46): the size comes with its signal; there is none for transparent_bg.
	if display_viewport and not custom_material:
		if display_viewport.transparent_bg != _transparent_bg:
			_update_material()


# GXDK Advance (P46): processes only while there is a viewport to follow without a custom material.
func _update_processing() -> void:
	set_process(display_viewport != null and custom_material == null)


func _on_display_viewport_size_changed() -> void:
	if is_inside_tree() and display_viewport and not custom_material \
			and display_viewport.size != _viewport_size:
		_set_shader_parameters()
#endregion
