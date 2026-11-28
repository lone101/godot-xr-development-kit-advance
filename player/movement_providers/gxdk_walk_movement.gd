#-------------------------------------------------------------------------------
# gxdk_walk_movement.gd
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
class_name GXDKWalkMovement
extends GXDKMovementProvider

## Locomoción a pie con los dos sticks: andar con uno y girar, saltar y agacharse con el otro.
##
## Proveedor de movimiento para escenas en las que el jugador está en el suelo. Va como hijo (o
## descendiente) del [CharacterBody3D] del jugador, junto a su [GXDKLocomotionHandler], que aplica
## la gravedad y hace [method CharacterBody3D.move_and_slide]: este nodo solo ajusta
## [member CharacterBody3D.velocity] y gira el cuerpo.[br][br]
## [b]Stick de andar[/b] ([member move_hand], por defecto el izquierdo): adelante, atrás y de lado,
## solo con los pies en el suelo. Al soltarlo el jugador se para en seco (sin inercia, mejor para el
## confort).[br]
## [b]Stick de girar[/b] ([member turn_hand], por defecto el derecho), eje X: giro a pasos de
## [member snap_turn_angle] (un paso por empujón; hay que soltar para el siguiente) o suave, según
## [member turn_mode]. Eje Y, si se activan: arriba salta ([member jump_enabled]) y abajo alterna
## agachado ([member crouch_enabled]), que solo baja la velocidad; la altura de la cámara la sigue
## dando el visor.[br][br]
## Lee los mandos de los trackers del [XRServer] por mano, así que no necesita nodos
## [XRController3D] en el rig y funciona igual con [GXDKDesktopSimulator]. Viene de
## [code]LocomocionPie[/code] del juego [i]the game[/i].

## Se emite al girar a pasos, con el ángulo girado (radianes; positivo, a la izquierda).
signal snap_turned(angle: float)
## Se emite al saltar.
signal jumped
## Se emite al agacharse o levantarse.
signal crouch_changed(is_crouched: bool)

## Mano de un stick.
enum Hand {
	## Mando izquierdo.
	LEFT,
	## Mando derecho.
	RIGHT,
}

## Cómo se gira con el stick.
enum TurnMode {
	## A pasos de [member snap_turn_angle]: lo más cómodo para la mayoría.
	SNAP,
	## Continuo, a [member smooth_turn_speed] por segundo a fondo.
	SMOOTH,
	## Sin giro con el stick (solo girándose de verdad).
	NONE,
}

## Hacia dónde es «adelante» al andar.
enum MoveDirection {
	## Hacia donde mira el cuerpo. En el rig de GXDK, [GXDKPhysicalMovementHandler] gira el cuerpo
	## con la cabeza, así que es hacia donde se mira (sin cabeceo).
	BODY,
	## Hacia donde apunta el mando de andar (pose [code]aim[/code]), en horizontal.
	CONTROLLER,
}

#region Export variables
@export_group("Input")

## Acción [code]Vector2[/code] del action map de OpenXR que mueve (el stick).
@export var move_action: String = "primary"

## Mando cuyo stick anda.
@export var move_hand: Hand = Hand.LEFT

## Acción [code]Vector2[/code] que gira, salta y agacha. Puede ser la misma que
## [member move_action] si los sticks son de manos distintas.
@export var turn_action: String = "primary"

## Mando cuyo stick gira.
@export var turn_hand: Hand = Hand.RIGHT

## Zona muerta del stick de andar (radial). Por debajo no se anda; por encima, la velocidad se
## reparte de 0 a 1.
@export_range(0.0, 0.9, 0.01) var move_dead_zone: float = 0.15

## Empuje del stick de girar a partir del cual cuenta un giro a pasos, un salto o un agache.
@export_range(0.1, 1.0, 0.01) var press_threshold: float = 0.6

## Empuje por debajo del cual el stick de girar se considera suelto y se rearma.
@export_range(0.0, 0.9, 0.01) var release_threshold: float = 0.3

@export_group("Movement")

## Velocidad hacia delante con el stick a fondo.
@export_range(0.0, 10.0, 0.1, "suffix:m/s") var forward_speed: float = 2.5

## Velocidad hacia atrás con el stick a fondo (andar hacia atrás marea más).
@export_range(0.0, 10.0, 0.1, "suffix:m/s") var backward_speed: float = 2.0

## Velocidad de lado con el stick a fondo.
@export_range(0.0, 10.0, 0.1, "suffix:m/s") var strafe_speed: float = 2.0

## Aceleración hacia la velocidad del stick. 0 = instantánea: arranca y para en seco, lo más
## cómodo en VR (la aceleración es lo que marea).
@export_range(0.0, 100.0, 0.1, "suffix:m/s²") var acceleration: float = 0.0

## Hacia dónde es «adelante».
@export var move_direction: MoveDirection = MoveDirection.BODY

@export_group("Turning")

## Cómo se gira con el stick.
@export var turn_mode: TurnMode = TurnMode.SNAP:
	set(value):
		turn_mode = value
		notify_property_list_changed()

## Ángulo de cada paso de giro.
@export_range(5.0, 180.0, 0.1, "radians_as_degrees") var snap_turn_angle: float = deg_to_rad(30.0)

## Velocidad del giro suave con el stick a fondo.
@export_range(0.0, 360.0, 0.1, "radians_as_degrees", "suffix:°/s")
var smooth_turn_speed: float = deg_to_rad(90.0)

@export_group("Jump and crouch")

## Si está activo, el stick de girar hacia arriba salta (solo con los pies en el suelo).
## Apagado por defecto: saltar con el stick marea a mucha gente.
@export var jump_enabled: bool = false:
	set(value):
		jump_enabled = value
		notify_property_list_changed()

## Velocidad vertical del salto (con la gravedad de la Tierra, 4 m/s suben unos 0,8 m).
@export_range(0.0, 20.0, 0.1, "suffix:m/s") var jump_velocity: float = 4.0

## Si está activo, el stick de girar hacia abajo alterna agachado.
@export var crouch_enabled: bool = false:
	set(value):
		crouch_enabled = value
		if not value:
			crouched = false
		notify_property_list_changed()

## Factor de velocidad agachado.
@export_range(0.0, 1.0, 0.01) var crouch_speed_factor: float = 0.5
#endregion

#region Public variables
## Si el jugador va agachado (solo cambia la velocidad). Se puede poner desde el juego.
var crouched: bool = false:
	set(value):
		if crouched == value:
			return
		crouched = value
		crouch_changed.emit(value)

## Multiplica la velocidad de andar (1 = normal). Para frenar al jugador desde el juego (un
## efecto, una zona de barro, una cinemática) sin tocar las velocidades configuradas.
var speed_multiplier: float = 1.0
#endregion

#region Private variables
# Un giro a pasos por empujón: se rearma al soltar el stick.
var _turn_ready: bool = true
# Igual para el salto y el agache, en el eje Y del stick de girar.
var _jump_ready: bool = true
var _crouch_ready: bool = true
# Velocidad vertical que llevaría ahora el salto sin freno (0 = no se está saltando).
var _jump_speed: float = 0.0
#endregion

#region Public functions
## Velocidad horizontal que pide ahora el stick de andar, en el mundo (sin aplicarla).
func get_desired_velocity() -> Vector3:
	if not _character_body:
		return Vector3.ZERO
	var local := _desired_local_velocity(_get_stick(move_hand, move_action))
	return _move_basis() * local
#endregion

#region Private functions
# Verifies if we have a valid configuration.
func _get_configuration_warnings() -> PackedStringArray:
	var warnings := super._get_configuration_warnings()

	if move_action == turn_action and move_hand == turn_hand \
			and (turn_mode != TurnMode.NONE or jump_enabled or crouch_enabled):
		warnings.push_back("The move and turn sticks are the same: walking will also turn")
	if release_threshold >= press_threshold:
		warnings.push_back("release_threshold should be lower than press_threshold")

	# Return warnings
	return warnings


# Hide the properties that don't apply.
func _validate_property(property: Dictionary) -> void:
	var hidden := false
	match property.name:
		"snap_turn_angle":
			hidden = turn_mode != TurnMode.SNAP
		"smooth_turn_speed":
			hidden = turn_mode != TurnMode.SMOOTH
		"jump_velocity":
			hidden = not jump_enabled
		"crouch_speed_factor":
			hidden = not crouch_enabled
	if hidden:
		property.usage = PROPERTY_USAGE_NONE


# Node was added to our scene tree
func _enter_tree() -> void:
	super._enter_tree()
	_turn_ready = true
	_jump_ready = true
	_crouch_ready = true
	_jump_speed = 0.0


## Called by our locomotion handler.
func _process_locomotion(delta: float) -> void:
	if not enabled or not _character_body or not _locomotion_handler:
		return

	var turn := _get_stick(turn_hand, turn_action)
	_process_turn(turn.x, delta)
	_keep_jump(delta)
	_process_jump_and_crouch(turn.y)
	_process_move(_get_stick(move_hand, move_action), delta)


# Andar: solo con los pies en el suelo; en el aire se conserva la velocidad que se llevaba.
func _process_move(stick: Vector2, delta: float) -> void:
	if not _locomotion_handler.is_on_floor():
		return

	# Velocidad en el espacio del cuerpo, para no tocar su componente vertical (salto, gravedad).
	var body_basis := _character_body.global_basis
	var local_velocity := body_basis.inverse() * _character_body.velocity
	var target := body_basis.inverse() * (_move_basis() * _desired_local_velocity(stick))
	if acceleration <= 0.0:
		local_velocity.x = target.x
		local_velocity.z = target.z
	else:
		local_velocity.x = move_toward(local_velocity.x, target.x, acceleration * delta)
		local_velocity.z = move_toward(local_velocity.z, target.z, acceleration * delta)
	_character_body.velocity = body_basis * local_velocity


# Velocidad en el espacio de «adelante» (-Z) que pide el stick, con la zona muerta aplicada.
func _desired_local_velocity(stick: Vector2) -> Vector3:
	var length := stick.length()
	if length <= move_dead_zone:
		return Vector3.ZERO
	# Reparte el recorrido que queda fuera de la zona muerta de 0 a 1.
	var scaled := stick / length * minf((length - move_dead_zone) / (1.0 - move_dead_zone), 1.0)
	var factor := speed_multiplier * (crouch_speed_factor if crouched else 1.0)
	var forward := scaled.y * (forward_speed if scaled.y > 0.0 else backward_speed)
	return Vector3(scaled.x * strafe_speed, 0.0, -forward) * factor


# Base de «adelante»: la del cuerpo, o la del mando de andar girada solo en el eje del cuerpo.
func _move_basis() -> Basis:
	var body_basis := _character_body.global_basis
	if move_direction == MoveDirection.CONTROLLER:
		var tracker := _get_tracker(move_hand)
		var pose := tracker.get_pose(&"aim") if tracker else null
		if pose and pose.has_tracking_data:
			var aim := (XRServer.world_origin * pose.get_adjusted_transform()).basis
			var up := body_basis.y.normalized()
			var forward := (-aim.z).slide(up)
			if forward.length_squared() > 0.0001:
				forward = forward.normalized()
				return Basis(up.cross(-forward).normalized(), up, -forward)
	return body_basis.orthonormalized()


# Giro: a pasos (un paso por empujón) o suave, alrededor del eje vertical del cuerpo. En el rig de
# GXDK el cuerpo está bajo el cuello, así que se gira alrededor de la cabeza.
func _process_turn(x: float, delta: float) -> void:
	match turn_mode:
		TurnMode.SNAP:
			if absf(x) >= press_threshold and _turn_ready:
				_turn_ready = false
				var angle := -signf(x) * snap_turn_angle
				_rotate_body(angle)
				snap_turned.emit(angle)
			elif absf(x) < release_threshold:
				_turn_ready = true
		TurnMode.SMOOTH:
			if absf(x) > release_threshold:
				_rotate_body(-x * smooth_turn_speed * delta)


func _rotate_body(angle: float) -> void:
	var body_basis := _character_body.global_basis
	_character_body.global_basis = body_basis.rotated(body_basis.y.normalized(), angle)


# Salto (arriba) y agache (abajo, alterna), cada uno una vez por empujón.
func _process_jump_and_crouch(y: float) -> void:
	if jump_enabled and y >= press_threshold and _jump_ready \
			and _locomotion_handler.is_on_floor():
		_jump_ready = false
		var body_basis := _character_body.global_basis
		var local_velocity := body_basis.inverse() * _character_body.velocity
		local_velocity.y = jump_velocity
		_character_body.velocity = body_basis * local_velocity
		_jump_speed = jump_velocity
		jumped.emit()
	elif crouch_enabled and y <= -press_threshold and _crouch_ready:
		_crouch_ready = false
		crouched = not crouched

	if absf(y) < release_threshold:
		_jump_ready = true
		_crouch_ready = true


# Mantiene la subida del salto mientras el handler aún nos da en el suelo. GXDKRaycastBody sujeta el
# cuerpo al suelo con un PID que lo deja en reposo unos centímetros por debajo y que, en esa franja,
# frena la subida: sin esto, 4 m/s solo suben 0,27 m en vez de 0,8. Hay que ir después de
# GXDKRaycastBody en el árbol (en el prefab, cualquier hijo añadido lo está) para corregir su freno.
func _keep_jump(delta: float) -> void:
	if _jump_speed <= 0.0:
		return
	_jump_speed -= _character_body.get_gravity().length() * delta
	var on_floor := _locomotion_handler.is_on_floor()
	if _jump_speed <= 0.0 or not on_floor or _character_body.is_on_ceiling():
		_jump_speed = 0.0
		return
	var body_basis := _character_body.global_basis
	var local_velocity := body_basis.inverse() * _character_body.velocity
	local_velocity.y = maxf(local_velocity.y, _jump_speed)
	_character_body.velocity = body_basis * local_velocity


# Tracker del mando de esa mano ([code]left_hand[/code] o [code]right_hand[/code] en OpenXR).
func _get_tracker(hand: Hand) -> XRControllerTracker:
	var wanted := XRPositionalTracker.TRACKER_HAND_LEFT if hand == Hand.LEFT \
			else XRPositionalTracker.TRACKER_HAND_RIGHT
	var trackers := XRServer.get_trackers(XRServer.TRACKER_CONTROLLER)
	for path in trackers:
		var tracker := trackers[path] as XRControllerTracker
		if tracker and tracker.hand == wanted:
			return tracker
	return null


func _get_stick(hand: Hand, action: String) -> Vector2:
	var tracker := _get_tracker(hand)
	if not tracker:
		return Vector2.ZERO
	var value: Variant = tracker.get_input(action)
	return value if value is Vector2 else Vector2.ZERO
#endregion
