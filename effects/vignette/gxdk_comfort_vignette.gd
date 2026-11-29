#-------------------------------------------------------------------------------
# gxdk_comfort_vignette.gd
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

class_name GXDKComfortVignette
extends Node3D

## Comfort vignette: darkens the edge of the view while the player moves or turns with
## artificial locomotion, to reduce motion sickness.
##
## It goes as a child of the [XRCamera3D]. It needs no wiring to any movement provider: it
## measures how much the [XROrigin3D] moves and turns every physics frame (what
## [GXDKWalkMovement], [GXDKDirectMovement] or any other moves), not the head. Walking for real
## around the room does not turn it on. A sudden one-frame turn (snap turn) gives a flash that
## fades by itself, and a jump of more than [member teleport_distance] (teleport) does not
## count.[br]
## It draws a quad in clip space, like [GXDKEffectFade], so it covers each eye; it is only
## visible while [member intensity] is above 0, so it costs nothing at rest.

## Emitted when [member intensity] changes.
signal intensity_changed(intensity: float)

## Turns the vignette on or off. Off, it stays at 0.
@export var enabled: bool = true:
	set(value):
		enabled = value
		if not enabled:
			_set_intensity(0.0)

## Maximum intensity (0-1) it reaches with movement and turning.
@export_range(0.0, 1.0, 0.01) var max_intensity: float = 0.8

## Radius of the clear opening at intensity 1 (1.0 is the edge of the view, at mid height).
@export_range(0.0, 1.5, 0.01) var radius: float = 0.55

## Width of the gradient between clear and dark.
@export_range(0.01, 1.0, 0.01) var softness: float = 0.3

## Colour of the vignette.
@export var color: Color = Color.BLACK

## Render layers of the quad (the same as [GXDKEffectFade], so the spectator does not see it).
@export_flags_3d_render var layers: int = 2:
	set(value):
		layers = value
		if _quad:
			_quad.layers = layers

@export_group("Triggers")

## Speed (m/s) below which there is no vignette.
@export_range(0.0, 10.0, 0.05, "suffix:m/s") var speed_start: float = 0.3

## Speed (m/s) at which it reaches [member max_intensity].
@export_range(0.1, 20.0, 0.05, "suffix:m/s") var speed_full: float = 2.5

## Continuous turn below which there is no vignette.
@export_range(0.0, 360.0, 1.0, "radians_as_degrees", "suffix:°/s")
var turn_start: float = deg_to_rad(20.0)

## Continuous turn at which it reaches [member max_intensity].
@export_range(1.0, 720.0, 1.0, "radians_as_degrees", "suffix:°/s")
var turn_full: float = deg_to_rad(120.0)

## A turn bigger than this in a single frame is treated as a snap turn: a flash of
## [member snap_flash].
@export_range(1.0, 180.0, 1.0, "radians_as_degrees") var snap_angle: float = deg_to_rad(10.0)

## Intensity of a snap turn's flash (then it fades with [member release]).
@export_range(0.0, 1.0, 0.01) var snap_flash: float = 0.6

## A jump bigger than this (m) in a single frame is a teleport and does not count.
@export_range(0.1, 10.0, 0.1, "suffix:m") var teleport_distance: float = 1.0

## How much the intensity rises per second when starting to move.
@export_range(0.1, 50.0, 0.1, "suffix:/s") var attack: float = 6.0

## How much the intensity falls per second when stopping.
@export_range(0.1, 50.0, 0.1, "suffix:/s") var release: float = 2.0

@export_group("")

## [XROrigin3D] that is measured. Empty: the first one among the parents.
@export var origin_path: NodePath

## Current intensity (0-1). Normally the node computes it; assigning it gives a flash that fades
## with [member release].
var intensity: float:
	get:
		return _intensity
	set(value):
		_set_intensity(value)

var _intensity: float = 0.0
var _last_motion := Vector2.ZERO
var _origin: Node3D
var _previous: Transform3D
var _has_previous: bool = false
var _quad: MeshInstance3D
var _material: ShaderMaterial


## One-off flash (for example, from a movement of the game's own): the intensity rises to at
## least [param amount] and then fades with [member release].
func add_impulse(amount: float) -> void:
	if enabled:
		_set_intensity(maxf(_intensity, clampf(amount, 0.0, 1.0)))


## Artificial speed (m/s) and turn (rad/s) measured in the last physics frame.
func get_last_motion() -> Vector2:
	return _last_motion



func _ready() -> void:
	var mesh := QuadMesh.new()
	mesh.size = Vector2(2.0, 2.0)
	_material = ShaderMaterial.new()
	_material.shader = load(
		"res://addons/godot-xr-development-kit/effects/vignette/gxdk_comfort_vignette.gdshader")
	# Below GXDKEffectFade's fade (50).
	_material.render_priority = 40
	_quad = MeshInstance3D.new()
	_quad.mesh = mesh
	_quad.material_override = _material
	_quad.position = Vector3(0.0, 0.0, -0.5)
	_quad.layers = layers
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The quad is drawn in clip space: the camera must never cull it.
	_quad.extra_cull_margin = 16384.0
	_quad.visible = false
	add_child(_quad, false, Node.INTERNAL_MODE_BACK)
	_origin = get_node_or_null(origin_path) as Node3D if not origin_path.is_empty() else null
	if not _origin:
		var node := get_parent()
		while node and not node is XROrigin3D:
			node = node.get_parent()
		_origin = node as Node3D


func _physics_process(delta: float) -> void:
	if not _origin or delta <= 0.0:
		return
	var now := _origin.global_transform
	var target := 0.0
	if _has_previous and enabled:
		# What the origin moved, applied to the point of view: the head does not count.
		var change := now * _previous.affine_inverse()
		var eye := global_position
		var moved := (change * eye - eye).length()
		var turned := change.basis.get_rotation_quaternion().get_angle()
		var speed := 0.0 if moved > teleport_distance else moved / delta
		var turn_rate := turned / delta
		if turned > snap_angle:
			add_impulse(snap_flash)
			turn_rate = 0.0
		_last_motion = Vector2(speed, turn_rate)
		target = maxf(_ramp(speed, speed_start, speed_full), _ramp(turn_rate, turn_start, turn_full))
		target *= max_intensity
	_previous = now
	_has_previous = true
	var rate := attack if target > _intensity else release
	_set_intensity(move_toward(_intensity, target, rate * delta))


func _ramp(value: float, start: float, full: float) -> float:
	if full <= start:
		return 1.0 if value > start else 0.0
	return clampf((value - start) / (full - start), 0.0, 1.0)


func _set_intensity(value: float) -> void:
	value = clampf(value, 0.0, 1.0)
	var changed := not is_equal_approx(value, _intensity)
	if not changed and (not _quad or _quad.visible == (value > 0.001)):
		return
	_intensity = value
	if _quad:
		_quad.visible = _intensity > 0.001
		_material.set_shader_parameter("intensity", _intensity)
		_material.set_shader_parameter("radius", radius)
		_material.set_shader_parameter("softness", softness)
		_material.set_shader_parameter("color", Color(color.r, color.g, color.b))
	if changed:
		intensity_changed.emit(_intensity)
