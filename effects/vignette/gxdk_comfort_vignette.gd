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

## Viñeta de confort: oscurece la periferia de la vista mientras el jugador se mueve o gira
## con locomoción artificial, para reducir el mareo.
##
## Va como hijo de la [XRCamera3D]. No hace falta conectarla a ningún proveedor de movimiento:
## mide cuánto se mueve y gira el [XROrigin3D] en cada frame de física (lo que mueven
## [GXDKWalkMovement], [GXDKDirectMovement] o cualquier otro), no la cabeza. Andar de verdad por la
## habitación no la enciende. Un giro brusco de un frame (giro a pasos) da un destello que se
## apaga solo, y un salto de más de [member teleport_distance] (teletransporte) no cuenta.[br]
## Pinta un cuadrado en espacio de recorte, como [GXDKEffectFade], así que cubre cada ojo; solo
## está visible mientras [member intensity] es mayor que 0, para no costar nada en reposo.

## Se emite cuando cambia [member intensity].
signal intensity_changed(intensity: float)

## Encender o apagar la viñeta. Apagada, se queda en 0.
@export var enabled: bool = true:
	set(value):
		enabled = value
		if not enabled:
			_set_intensity(0.0)

## Intensidad máxima (0-1) a la que llega con el movimiento y el giro.
@export_range(0.0, 1.0, 0.01) var max_intensity: float = 0.8

## Radio de la abertura sin oscurecer a intensidad 1 (1,0 es el borde de la vista, a media altura).
@export_range(0.0, 1.5, 0.01) var radius: float = 0.55

## Anchura del degradado entre lo claro y lo oscuro.
@export_range(0.01, 1.0, 0.01) var softness: float = 0.3

## Color de la viñeta.
@export var color: Color = Color.BLACK

## Capas de render del cuadrado (las mismas que [GXDKEffectFade], para que el espectador no la vea).
@export_flags_3d_render var layers: int = 2:
	set(value):
		layers = value
		if _quad:
			_quad.layers = layers

@export_group("Triggers")

## Velocidad (m/s) por debajo de la cual no hay viñeta.
@export_range(0.0, 10.0, 0.05, "suffix:m/s") var speed_start: float = 0.3

## Velocidad (m/s) a la que llega a [member max_intensity].
@export_range(0.1, 20.0, 0.05, "suffix:m/s") var speed_full: float = 2.5

## Giro continuo por debajo del cual no hay viñeta.
@export_range(0.0, 360.0, 1.0, "radians_as_degrees", "suffix:°/s")
var turn_start: float = deg_to_rad(20.0)

## Giro continuo al que llega a [member max_intensity].
@export_range(1.0, 720.0, 1.0, "radians_as_degrees", "suffix:°/s")
var turn_full: float = deg_to_rad(120.0)

## Un giro mayor que este en un solo frame se trata como giro a pasos: destello de
## [member snap_flash].
@export_range(1.0, 180.0, 1.0, "radians_as_degrees") var snap_angle: float = deg_to_rad(10.0)

## Intensidad del destello de un giro a pasos (luego se apaga con [member release]).
@export_range(0.0, 1.0, 0.01) var snap_flash: float = 0.6

## Un salto mayor que este (m) en un solo frame es un teletransporte y no cuenta.
@export_range(0.1, 10.0, 0.1, "suffix:m") var teleport_distance: float = 1.0

## Cuánto sube la intensidad por segundo al empezar a moverse.
@export_range(0.1, 50.0, 0.1, "suffix:/s") var attack: float = 6.0

## Cuánto baja la intensidad por segundo al parar.
@export_range(0.1, 50.0, 0.1, "suffix:/s") var release: float = 2.0

@export_group("")

## [XROrigin3D] que se mide. Vacío: el primero que haya entre los padres.
@export var origin_path: NodePath

## Intensidad actual (0-1). Normalmente la calcula el nodo; asignarla da un destello que se apaga
## con [member release].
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


## Destello puntual (por ejemplo, desde un movimiento propio del juego): la intensidad sube al
## menos a [param amount] y luego se apaga con [member release].
func add_impulse(amount: float) -> void:
	if enabled:
		_set_intensity(maxf(_intensity, clampf(amount, 0.0, 1.0)))


## Velocidad (m/s) y giro (rad/s) artificiales medidos en el último frame de física.
func get_last_motion() -> Vector2:
	return _last_motion



func _ready() -> void:
	var mesh := QuadMesh.new()
	mesh.size = Vector2(2.0, 2.0)
	_material = ShaderMaterial.new()
	_material.shader = load(
		"res://addons/godot-xr-development-kit/effects/vignette/gxdk_comfort_vignette.gdshader")
	# Debajo del fundido de GXDKEffectFade (50).
	_material.render_priority = 40
	_quad = MeshInstance3D.new()
	_quad.mesh = mesh
	_quad.material_override = _material
	_quad.position = Vector3(0.0, 0.0, -0.5)
	_quad.layers = layers
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# El cuadrado se dibuja en espacio de recorte: que la cámara no lo descarte nunca.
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
		# Lo que ha movido el origen, aplicado al punto de vista: la cabeza no cuenta.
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
