#-------------------------------------------------------------------------------
# gxdk_handle_joint.gd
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
class_name GXDKHandleJoint
extends Node3D

## Pieza articulada que se mueve tirando de un asa: puerta, cajón, palanca o pomo giratorio.
##
## Va en el eje de la pieza (la bisagra de una puerta, el frente de un cajón cerrado, el eje de
## una palanca o de un pomo) y la pieza cuelga de él: su malla, su colisión y uno o más
## [GXDKHandle], que son lo que coge la mano. Mientras una mano sujeta un asa, este nodo sigue al
## mando dentro de sus límites:[br]
## - [constant HINGE]: gira alrededor de [member axis] siguiendo la posición de la mano (puertas,
##   tapas, palancas).[br]
## - [constant SLIDER]: se desliza por [member axis] siguiendo la posición de la mano (cajones,
##   correderas).[br]
## - [constant TWIST]: gira alrededor de [member axis] siguiendo el giro de la muñeca (pomos,
##   grifos, válvulas, diales).[br][br]
## El movimiento es cinemático: la pieza no tiene física propia, así que no empuja ni lanza al
## jugador, y [GXDKHandle] impide que GXDK trate el asa como una agarradera para trepar. Si la
## pieza lleva colisión, que sea un [AnimatableBody3D] (o un [StaticBody3D]) dentro de este nodo:
## mientras se arrastra no choca con la mano que la mueve ni, con
## [member ignore_player_while_held], con el cuerpo del jugador.[br][br]
## [member value] es la posición de la pieza respecto a cómo está colocado el nodo con
## [code]value = 0[/code]: grados en [constant HINGE] y [constant TWIST], metros en
## [constant SLIDER]. Se puede cambiar en el editor para ver la pieza abierta. Viene de
## [code]PuertaTirador[/code] y [code]CajonTirador[/code] del juego [i]the game[/i].

## Se emite cuando cambia [member value].
signal value_changed(value: float)
## Se emite al llegar a un límite: [param is_max] es true en [member max_value].
signal limit_reached(is_max: bool)
## Se emite cuando una mano empieza a mover la pieza con [param handle].
signal grabbed(handle: GXDKHandle, pickup: GXDKPickup)
## Se emite cuando la última mano suelta la pieza.
signal released(handle: GXDKHandle, pickup: GXDKPickup)

## Cómo se mueve la pieza.
enum Motion {
	## Gira alrededor de [member axis] siguiendo la posición de la mano.
	HINGE,
	## Se desliza por [member axis] siguiendo la posición de la mano.
	SLIDER,
	## Gira alrededor de [member axis] siguiendo el giro de la muñeca.
	TWIST,
}

## Distancia mínima (m) de la mano al eje para medir su ángulo en [constant HINGE]: más cerca, el
## ángulo no es fiable y la pieza no se mueve.
const MIN_HINGE_RADIUS := 0.02

#region Export variables
## Cómo se mueve la pieza.
@export var motion: Motion = Motion.HINGE:
	set(new_value):
		var rest := _get_rest()
		motion = new_value
		_apply(rest)
		update_configuration_warnings()

## Eje de giro o de deslizamiento, en el espacio local de este nodo. En [constant HINGE] y
## [constant TWIST], el ángulo crece girando a izquierdas alrededor del eje (regla de la mano
## derecha); en [constant SLIDER], la distancia crece hacia donde apunta.
@export var axis: Vector3 = Vector3.UP:
	set(new_value):
		var rest := _get_rest()
		axis = new_value
		_apply(rest)
		update_configuration_warnings()

## Límite inferior de [member value] (grados o metros).
@export var min_value: float = 0.0:
	set(new_value):
		min_value = new_value
		update_configuration_warnings()

## Límite superior de [member value] (grados o metros).
@export var max_value: float = 90.0:
	set(new_value):
		max_value = new_value
		update_configuration_warnings()

## Posición actual (grados o metros), entre [member min_value] y [member max_value].
@export var value: float = 0.0:
	set(new_value):
		var rest := _get_rest()
		var old := value
		value = clampf(new_value, min_value, max_value) if min_value <= max_value else new_value
		_apply(rest)
		if not is_equal_approx(old, value) and is_inside_tree() \
				and not Engine.is_editor_hint():
			value_changed.emit(value)
			_check_limits(old)

## Si es true, la pieza no se mueve al tirar de sus asas (una puerta cerrada con llave). Las asas
## se siguen cogiendo, pero no hacen trepar al jugador.
@export var locked: bool = false

## Posición a la que vuelve la pieza al soltarla, a [member return_speed].
@export var return_value: float = 0.0

## Velocidad (grados o metros por segundo) a la que vuelve a [member return_value] cuando nadie
## la sujeta. 0 = se queda donde se suelta. Para palancas con muelle o puertas que se cierran solas.
@export_range(0.0, 1000.0, 0.01, "or_greater") var return_speed: float = 0.0:
	set(new_value):
		return_speed = new_value
		_update_processing()

## Si es true, mientras una mano sujeta la pieza, sus cuerpos de colisión no chocan con el cuerpo
## del jugador (como hace GXDK con lo que se coge): una puerta que se abre hacia el jugador no lo
## empuja. GXDK quita la excepción cuando dejan de tocarse, no antes.
@export var ignore_player_while_held: bool = true
#endregion


#region Private variables
# Transform del nodo con value = 0, en el espacio del padre (en juego; en el editor se calcula).
var _rest: Transform3D
var _has_rest: bool = false
# Manos que sujetan la pieza: { handle, pickup, bodies (excepciones añadidas) }. La primera mueve.
var _holders: Array[Dictionary] = []
# Excepciones de los cuerpos de la pieza con el jugador, mientras alguien la sujeta.
var _player_pairs: Array = []
# Referencia del arrastre de la mano activa.
var _drag_start_value: float = 0.0
var _drag_reference: Vector3
var _drag_angle: float = 0.0
var _drag_twist_axis: int = 0
var _tween: Tween
#endregion


#region Public functions
## true si alguna mano sujeta la pieza.
func is_held() -> bool:
	return not _holders.is_empty()


## Posición entre los límites, de 0 ([member min_value]) a 1 ([member max_value]).
func get_ratio() -> float:
	if is_equal_approx(min_value, max_value):
		return 0.0
	return clampf((value - min_value) / (max_value - min_value), 0.0, 1.0)


## Lleva la pieza a [param target] (grados o metros) en [param duration] segundos, por ejemplo
## para abrir o cerrar con un botón. No hace nada mientras una mano la sujeta.
func move_to(target: float, duration: float = 0.3) -> void:
	if is_held():
		return
	_kill_tween()
	if duration <= 0.0 or not is_inside_tree():
		value = target
		return
	_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(self, "value", clampf(target, min_value, max_value), duration)


## Empieza a mover la pieza con la mano de [param pickup] en [param handle]. Lo llama
## [GXDKHandle] al cogerse.
func begin_drag(handle: GXDKHandle, pickup: GXDKPickup) -> void:
	for h in _holders:
		if h["pickup"] == pickup:
			return
	var holder := {"handle": handle, "pickup": pickup, "bodies": []}
	_add_exceptions(holder)
	_holders.append(holder)
	if _holders.size() == 1:
		_kill_tween()
		_start_reference(pickup)
		_update_processing()
		grabbed.emit(handle, pickup)


## Mueve la pieza con el mando de [param pickup] en [param controller_target] (global). Lo llama
## [GXDKHandle] en cada frame de física mientras se sujeta; solo cuenta la primera mano.
func drag(pickup: GXDKPickup, controller_target: Transform3D) -> void:
	if _holders.is_empty() or _holders[0]["pickup"] != pickup:
		return
	if locked:
		# Si se desbloquea con la mano en el asa, la pieza parte de donde está la mano entonces.
		_start_reference(pickup)
		return
	var parent_inv := _get_parent_transform().affine_inverse()
	var a := _axis_in_parent()
	if a == Vector3.ZERO:
		return
	var target := value
	match motion:
		Motion.SLIDER:
			var p := parent_inv * controller_target.origin
			target = _drag_start_value + (p - _drag_reference).dot(a)
		_:
			var v := _drag_vector(parent_inv, controller_target, a)
			if v == Vector3.ZERO:
				return
			_drag_angle += atan2(_drag_reference.cross(v).dot(a), _drag_reference.dot(v))
			_drag_reference = v
			target = _drag_start_value + rad_to_deg(_drag_angle)
	var clamped := clampf(target, min_value, max_value)
	value = clamped
	if not is_equal_approx(clamped, target):
		# Contra un límite, la referencia se queda en la mano: al volver, la pieza la sigue en el
		# acto, sin tener que deshacer lo que la mano se pasó.
		_start_reference(pickup)


## Deja de mover la pieza con [param pickup]. Lo llama [GXDKHandle] al soltarse. Si otra mano
## sigue sujetándola, pasa a moverla ella.
func end_drag(pickup: GXDKPickup) -> void:
	for i in _holders.size():
		var holder: Dictionary = _holders[i]
		if holder["pickup"] != pickup:
			continue
		_remove_pairs(holder["bodies"])
		_holders.remove_at(i)
		if i == 0 and not _holders.is_empty():
			_start_reference(_holders[0]["pickup"])
		elif _holders.is_empty():
			_remove_pairs(_player_pairs)
			_update_processing()
			released.emit(holder["handle"], pickup)
		return
#endregion


#region Private functions
func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if axis.is_zero_approx():
		warnings.append("The axis can't be zero.")
	if min_value > max_value:
		warnings.append("min_value is greater than max_value.")
	if find_children("*", "GXDKHandle", true, false).is_empty():
		warnings.append("Add a GXDKHandle as a descendant so the player can move this part.")
	return warnings


func _ready() -> void:
	_rest = _get_rest()
	_has_rest = not Engine.is_editor_hint()
	_update_processing()


func _exit_tree() -> void:
	for holder in _holders:
		_remove_pairs(holder["bodies"])
	_remove_pairs(_player_pairs)
	_holders.clear()


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or is_held() or return_speed <= 0.0:
		return
	if (_tween and _tween.is_valid()) or is_equal_approx(value, return_value):
		return
	value = move_toward(value, return_value, return_speed * delta)


func _update_processing() -> void:
	set_physics_process(not Engine.is_editor_hint() and return_speed > 0.0)


func _kill_tween() -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = null


# Desplazamiento de la pieza para una posición dada, en el espacio de su reposo.
func _offset(motion_value: float) -> Transform3D:
	var a := axis.normalized()
	if a == Vector3.ZERO:
		return Transform3D()
	if motion == Motion.SLIDER:
		return Transform3D(Basis(), a * motion_value)
	return Transform3D(Basis(a, deg_to_rad(motion_value)), Vector3.ZERO)


# Transform de reposo (value = 0) en el espacio del padre.
func _get_rest() -> Transform3D:
	if _has_rest:
		return _rest
	return transform * _offset(value).affine_inverse()


# Mueve el nodo a value desde su reposo. Fuera del árbol no hace nada: al cargar la escena, el
# transform guardado ya lleva value, y los setters se llaman después de ponerlo.
func _apply(rest: Transform3D) -> void:
	if is_inside_tree():
		transform = rest * _offset(value)


func _get_parent_transform() -> Transform3D:
	var parent := get_parent_node_3d()
	return parent.global_transform if parent else Transform3D()


# Eje en el espacio del padre (unitario), o cero.
func _axis_in_parent() -> Vector3:
	return (_get_rest().basis * axis).normalized()


# Vector cuyo giro alrededor del eje se mide: de la bisagra a la mano en HINGE, un eje del mando
# en TWIST. En el espacio del padre, perpendicular al eje y unitario; cero si no sirve.
func _drag_vector(parent_inv: Transform3D, controller_target: Transform3D, a: Vector3) -> Vector3:
	var v: Vector3
	if motion == Motion.TWIST:
		v = (parent_inv.basis * controller_target.basis)[_drag_twist_axis]
	else:
		v = parent_inv * controller_target.origin - _get_rest().origin
	v -= a * v.dot(a)
	var min_length := MIN_HINGE_RADIUS if motion == Motion.HINGE else 0.1
	if v.length() < min_length:
		return Vector3.ZERO
	return v.normalized()


func _start_reference(pickup: GXDKPickup) -> void:
	var controller_target := pickup.get_controller_target()
	var parent_inv := _get_parent_transform().affine_inverse()
	var a := _axis_in_parent()
	_drag_start_value = value
	_drag_angle = 0.0
	if motion == Motion.SLIDER:
		_drag_reference = parent_inv * controller_target.origin
		return
	if motion == Motion.TWIST:
		# El eje del mando más perpendicular al de giro: el que mejor marca el giro de la muñeca.
		var b := parent_inv.basis * controller_target.basis
		_drag_twist_axis = 0
		for i in 3:
			if absf(b[i].normalized().dot(a)) < absf(b[_drag_twist_axis].normalized().dot(a)):
				_drag_twist_axis = i
	_drag_reference = _drag_vector(parent_inv, controller_target, a)
	if _drag_reference == Vector3.ZERO:
		# La mano está sobre el eje: se mide desde una perpendicular cualquiera.
		_drag_reference = a.cross(Vector3.UP if absf(a.y) < 0.9 else Vector3.RIGHT).normalized()


func _check_limits(old: float) -> void:
	if is_equal_approx(value, max_value) and not is_equal_approx(old, max_value):
		limit_reached.emit(true)
	elif is_equal_approx(value, min_value) and not is_equal_approx(old, min_value):
		limit_reached.emit(false)


# Cuerpos de la pieza (sin las asas): no chocan con la mano que la mueve ni con el jugador.
func _add_exceptions(holder: Dictionary) -> void:
	var pickup: GXDKPickup = holder["pickup"]
	var hand := pickup.get_xr_collision_hand()
	if hand:
		_add_pairs(hand, holder["bodies"])
	if ignore_player_while_held and _player_pairs.is_empty():
		var player := GXDKHandle.get_player_body(pickup)
		if player:
			_add_pairs(player, _player_pairs)


func _add_pairs(other: PhysicsBody3D, pairs: Array) -> void:
	for body in find_children("*", "PhysicsBody3D", true, false):
		if body is GXDKHandle or body == other:
			continue
		GXDK.add_collision_exception(other, body)
		pairs.append([other, body])


func _remove_pairs(pairs: Array) -> void:
	for pair in pairs:
		if is_instance_valid(pair[0]) and is_instance_valid(pair[1]):
			GXDK.remove_collision_exception(pair[0], pair[1])
	pairs.clear()
#endregion
