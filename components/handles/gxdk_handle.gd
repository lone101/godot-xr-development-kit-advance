#-------------------------------------------------------------------------------
# gxdk_handle.gd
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
class_name GXDKHandle
extends StaticBody3D

## Asa, pomo o tirador que se coge con [GXDKPickup] y mueve un [GXDKHandleJoint].
##
## Es un cuerpo pequeño con su [CollisionShape3D] sobre el asa, dentro de la pieza que mueve (la
## hoja de una puerta, el frente de un cajón, el brazo de una palanca). Al cogerlo, la mano se
## queda en el asa y sigue a la pieza mientras se mueve; el [GXDKHandleJoint] más cercano entre
## sus ancestros (o [member joint]) sigue al mando dentro de sus límites. Sin articulación es un
## asidero fijo que solo avisa con sus señales.[br][br]
## [b]No hace trepar ni lanza al jugador[/b], salvo con [member climb_when_locked]. GXDK coge los
## [StaticBody3D] y los cuerpos congelados como agarraderas estáticas: mueve al jugador en vez del
## objeto. Este cuerpo resuelve el agarre él mismo ([code]_xr_custom_pickup_handler[/code] devuelve
## true), así que GXDK no aplica esa lógica, ni en un límite ni, por defecto, con la pieza
## bloqueada ([member GXDKHandleJoint.locked]). Con [member climb_when_locked] y la pieza bloqueada
## (o sin articulación), devuelve false y GXDK hace del asa una agarradera para trepar (una puerta
## con llave, un peldaño articulado); necesita el parche P15 de [GXDKPickup].[br][br]
## [b]Dónde se pone la mano.[/b] Si el asa tiene un [GXDKGrabPoint] hijo, manda él (con sus poses
## de dedos), como en cualquier objeto de GXDK. Si no, y [member palm_normal] no es cero, la palma
## se coloca sobre el asa: mirando hacia ella, a [member palm_clearance] de su centro y, si es una
## barra, con los nudillos a lo largo de [member bar_axis]. Con la mano del avatar de
## [code]body/[/code] ([GXDKAvatarCollisionHand]) usa su
## [method GXDKAvatarCollisionHand.attach_palm_to], que conoce la palma del modelo; con la mano de
## GXDK, el mismo cálculo que GXDK hace al coger por la superficie. Con las dos a cero, la mano se
## queda donde la pone GXDK.[br][br]
## Va en la capa 19 ([constant DEFAULT_LAYER]) y no choca con nada: fuera de las capas 1-8 con las
## que choca el cuerpo del jugador, que si no tropezaría con el asa al cruzar una puerta. Añade la
## capa 19 a la [member GXDKPickup.collision_mask] de las manos.[br][br]
## [b]Manilla y pulsación.[/b] Con [member turn_node], esa pieza (la manilla o el pomo) gira
## [member turn_degrees] al coger el asa y vuelve al soltarla. Con [member press_action], la acción
## del mando (por ejemplo [code]"trigger"[/code]) alterna la pieza entre abierta y cerrada con la
## mano junto al asa, a menos de [member press_radius] y sin cogerla; la manilla gira y vuelve.
## Viene de
## [code]TiradorAgarrable[/code], [code]PuertaTirador[/code] y [code]PulsacionMano[/code] del juego
## [i]the game[/i].

## Se emite al coger el asa.
signal grabbed(pickup: GXDKPickup)
## Se emite al soltar el asa (también si se suelta por alejarse, ver [member release_distance]).
signal released(pickup: GXDKPickup)
## Se emite al pulsar [member press_action] con la mano junto al asa; [param opening] dice hacia
## dónde va la pieza (true, hacia [member GXDKHandleJoint.max_value]).
signal pressed(pickup: GXDKPickup, opening: bool)

## Capa de física por defecto de las asas (la 19, [constant GXDKPhysicsLayers.HANDLE]).
const DEFAULT_LAYER := GXDKPhysicsLayers.HANDLE
## Umbrales de una acción analógica: cuenta como pulsada por encima de [constant PRESS_ON] y como
## suelta por debajo de [constant PRESS_OFF] (histéresis, como [code]PulsacionMano[/code]).
const PRESS_ON := 0.8
const PRESS_OFF := 0.6

#region Export variables
## Articulación que mueve el asa. Vacío = el [GXDKHandleJoint] más cercano entre los ancestros.
@export var joint: GXDKHandleJoint:
	set(new_value):
		joint = new_value
		update_configuration_warnings()

## Hacia dónde sale el asa de su superficie, en el espacio de este cuerpo (la palma mira al revés).
## Cero = la mano se queda donde la pone GXDK.
@export var palm_normal: Vector3 = Vector3.ZERO

## Eje de la barra en el espacio de este cuerpo: los nudillos (del índice al meñique) corren por
## él. Cero en un pomo: se mantiene el giro que traía la mano.
@export var bar_axis: Vector3 = Vector3.ZERO

## Distancia (m) del centro del asa al centro de la palma, a lo largo de [member palm_normal].
@export_range(0.0, 0.2, 0.001, "or_greater") var palm_clearance: float = 0.03

## Si el mando se aleja más que esto (m) de donde está la mano en el asa (la pieza llegó a su
## límite o está bloqueada y el jugador sigue tirando), se suelta. 0 = nunca.
@export_range(0.0, 2.0, 0.01, "or_greater") var release_distance: float = 0.35

## Con la pieza bloqueada ([member GXDKHandleJoint.locked]) o sin articulación, el asa es una
## agarradera estática: GXDK mueve al jugador al tirar (trepar), como con un [StaticBody3D].
## Apagado (por defecto), nunca mueve al jugador.
@export var climb_when_locked: bool = false

@export_group("Lever turn")
## Pieza que gira al coger el asa: la manilla o el pomo (no tiene por qué ser este cuerpo). Gira
## sobre su propio origen. Vacío = no gira nada.
@export var turn_node: Node3D:
	set(new_value):
		if turn_node and _has_turn_rest:
			turn_node.transform = _turn_rest
		turn_node = new_value
		_has_turn_rest = false

## Eje de giro en el espacio de [member turn_node].
@export var turn_axis: Vector3 = Vector3.FORWARD

## Grados que gira [member turn_node] al coger el asa (el signo da el sentido). 0 = no gira.
@export_range(-180.0, 180.0, 0.5, "suffix:°") var turn_degrees: float = 0.0

## Segundos que tarda en girar al coger y en volver al soltar.
@export_range(0.0, 2.0, 0.01, "suffix:s") var turn_time: float = 0.15
@export_range(0.0, 2.0, 0.01, "suffix:s") var turn_return_time: float = 0.25

@export_group("Press")
## Acción del mando que, con la mano junto al asa y sin cogerla, alterna la pieza entre abierta
## ([member GXDKHandleJoint.max_value]) y cerrada ([member GXDKHandleJoint.min_value]). Analógica
## (con histéresis) o botón. Vacía = no se puede pulsar.
@export var press_action: String = "":
	set(new_value):
		press_action = new_value
		if is_inside_tree():
			set_physics_process(not press_action.is_empty() and not Engine.is_editor_hint())

## Distancia (m) de la mano al centro del asa para poder pulsar.
@export_range(0.01, 0.5, 0.005, "or_greater", "suffix:m") var press_radius: float = 0.08

## Segundos que tarda la pieza en abrirse o cerrarse al pulsar.
@export_range(0.0, 5.0, 0.01, "suffix:s") var press_time: float = 0.5
@export_group("")
#endregion


#region Private variables
var _pickups: Array[GXDKPickup] = []
var _turn_rest: Transform3D
var _has_turn_rest: bool = false
var _turn: float = 0.0
var _turn_tween: Tween
# Por pickup: true si su acción de pulsar está apretada (no vuelve a contar hasta soltarla).
var _press_state: Dictionary = {}
#endregion


#region Public functions
## Cuerpo del jugador al que pertenece la mano de [param pickup] (el [CollisionObject3D] padre de
## su [GXDKCollisionHand] o de su [XRController3D]); null si no hay.
static func get_player_body(pickup: GXDKPickup) -> PhysicsBody3D:
	var hand := pickup.get_xr_collision_hand()
	var body: CollisionObject3D
	if hand:
		body = hand.get_collision_parent()
	else:
		var controller := GXDK.get_xr_controller(pickup)
		if controller:
			body = GXDK.get_collision_object(controller)
	return body as PhysicsBody3D


## Alterna la pieza entre abierta y cerrada, como al pulsar [member press_action]. Devuelve
## true si la pieza se mueve (no lo hace bloqueada, sujeta o sin articulación).
func toggle(pickup: GXDKPickup = null) -> bool:
	var j := get_joint()
	if not j or j.locked or j.is_held():
		return false
	var opening := j.get_ratio() < 0.5
	j.move_to(j.max_value if opening else j.min_value, press_time)
	_turn_to(1.0, turn_time, true)
	pressed.emit(pickup, opening)
	return true


## true si ahora mismo el asa hace trepar: [member climb_when_locked] y la pieza bloqueada o sin
## articulación.
func is_climbable() -> bool:
	if not climb_when_locked:
		return false
	var j := get_joint()
	return j == null or j.locked


## Articulación que mueve el asa ([member joint] o el ancestro más cercano); null si no hay.
func get_joint() -> GXDKHandleJoint:
	if joint:
		return joint
	var node := get_parent()
	while node:
		if node is GXDKHandleJoint:
			return node
		node = node.get_parent()
	return null


## true si alguna mano sujeta el asa.
func is_held() -> bool:
	return not _pickups.is_empty()


## Pose global de la mano sobre el asa para [param pickup], como la calcula GXDK al coger por la
## superficie pero en el centro del asa y con [member palm_normal] y [member bar_axis]. Es la pose
## del nodo [GXDKPickup], no la de la mano. [code]Transform3D()[/code] si [member palm_normal] es
## cero.
func get_pickup_pose_on_handle(pickup: GXDKPickup) -> Transform3D:
	var g := global_transform.orthonormalized()
	var n := (g.basis * palm_normal).normalized()
	if n == Vector3.ZERO:
		return Transform3D()
	var is_left := false
	var hand := pickup.get_xr_collision_hand()
	if hand:
		is_left = hand.hand == 0
	else:
		var controller := GXDK.get_xr_controller(pickup)
		is_left = controller and \
			controller.get_tracker_hand() == XRPositionalTracker.TRACKER_HAND_LEFT
	# Mismos ejes que GXDKPickup al coger por la superficie: X hacia fuera de la palma en la
	# derecha (al revés en la izquierda) y Z por la línea de los nudillos.
	var x := -n if is_left else n
	var current := pickup.global_basis
	var z := (g.basis * bar_axis).normalized()
	z -= x * z.dot(x)
	if z.length_squared() < 1e-6:
		z = x.cross(current.y)
		if z.length_squared() < 1e-6:
			z = x.cross(current.z)
	z = z.normalized()
	if z.dot(current.z) < 0.0:
		z = -z
	var t := Transform3D(Basis(x, z.cross(x), z), g.origin + n * palm_clearance)
	return t * Transform3D(Basis(), -pickup.detection_offset)
#endregion


#region GXDKPickup hooks
## Lo llama [GXDKPickup] al coger el asa.
func picked_up(pickup: GXDKPickup) -> void:
	if pickup in _pickups:
		return
	_pickups.append(pickup)
	_fit_hand(pickup)
	_turn_to(1.0, turn_time)
	var j := get_joint()
	if j and not is_climbable():
		j.begin_drag(self, pickup)
	grabbed.emit(pickup)


## Lo llama [GXDKPickup] en cada frame de física mientras sujeta el asa. Devuelve true: el agarre
## lo resuelve el asa y GXDK no mueve al jugador (no trepa) ni empuja nada. Con
## [method is_climbable], devuelve false y GXDK lo trata como una agarradera estática.
func _xr_custom_pickup_handler(pickup: GXDKPickup, _delta: float,
		controller_target: Transform3D, _global_target: Transform3D) -> bool:
	var j := get_joint()
	if is_climbable():
		# Agarradera estática: que GXDK mueva al jugador (parche P15). La pieza no se arrastra,
		# así que el jugador vuelve a chocar con ella.
		if j:
			j.end_drag(pickup)
		return false
	if release_distance > 0.0:
		var hand := pickup.get_xr_collision_hand()
		var held_at := hand.global_position if hand else global_position
		if held_at.distance_to(controller_target.origin) > release_distance:
			pickup.drop_held_object()
			return true
	if j:
		# Por si se desbloqueó con la mano en el asa: empieza a arrastrar desde donde está.
		j.begin_drag(self, pickup)
		j.drag(pickup, controller_target)
	return true


## Lo llama [GXDKPickup] al soltar el asa. GXDK quita él solo la pose de la mano, que está puesta
## sobre este cuerpo.
func dropped(pickup: GXDKPickup) -> void:
	if pickup not in _pickups:
		return
	_pickups.erase(pickup)
	var j := get_joint()
	if j:
		j.end_drag(pickup)
	if _pickups.is_empty():
		_turn_to(0.0, turn_return_time)
	released.emit(pickup)
#endregion


#region Private functions
func _init() -> void:
	collision_layer = DEFAULT_LAYER
	collision_mask = 0


func _ready() -> void:
	set_physics_process(not press_action.is_empty() and not Engine.is_editor_hint())


# Pulsación con la mano junto al asa (ver [member press_action]).
func _physics_process(_delta: float) -> void:
	if press_action.is_empty():
		return
	for pickup: GXDKPickup in GXDKPickup._pickup_handlers:
		if not is_instance_valid(pickup):
			continue
		var hand := pickup.get_xr_collision_hand()
		var near := hand != null and pickup.get_picked_up() == null \
			and hand.global_position.distance_to(global_position) <= press_radius
		if not near:
			_press_state.erase(pickup)
			continue
		var value := _input_value(hand.get_input(press_action))
		if not _press_state.has(pickup):
			# Si la mano llega ya apretando, no cuenta hasta que suelte.
			_press_state[pickup] = value > PRESS_OFF
			continue
		if not _press_state[pickup] and value > PRESS_ON:
			_press_state[pickup] = true
			toggle(pickup)
		elif _press_state[pickup] and value < PRESS_OFF:
			_press_state[pickup] = false


static func _input_value(v: Variant) -> float:
	if v is float:
		return v
	if v is bool:
		return 1.0 if v else 0.0
	return 0.0


# Gira [member turn_node] hasta [param t] (0 reposo, 1 girada) en [param duration] segundos; con
# [param and_back], vuelve después.
func _turn_to(t: float, duration: float, and_back: bool = false) -> void:
	if not turn_node or is_zero_approx(turn_degrees) or turn_axis.is_zero_approx():
		return
	if not _has_turn_rest:
		_turn_rest = turn_node.transform
		_has_turn_rest = true
	if _turn_tween and _turn_tween.is_valid():
		_turn_tween.kill()
	if not is_inside_tree():
		_set_turn(t)
		return
	_turn_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_turn_tween.tween_method(_set_turn, _turn, t, maxf(duration, 0.001))
	if and_back:
		_turn_tween.tween_method(_set_turn, t, 0.0, maxf(turn_return_time, 0.001))


func _set_turn(t: float) -> void:
	_turn = t
	if turn_node and _has_turn_rest:
		turn_node.transform = _turn_rest \
			* Transform3D(Basis(turn_axis.normalized(), deg_to_rad(turn_degrees) * t), Vector3.ZERO)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if find_children("*", "CollisionShape3D", false, false).is_empty() \
			and find_children("*", "CollisionPolygon3D", false, false).is_empty():
		warnings.append("Add a CollisionShape3D so GXDKPickup can find this handle.")
	if not get_joint() and not climb_when_locked:
		warnings.append("No GXDKHandleJoint ancestor: this handle won't move anything.")
	return warnings


func _exit_tree() -> void:
	_press_state.clear()
	for pickup in _pickups.duplicate():
		if is_instance_valid(pickup) and pickup.get_picked_up() == self:
			pickup.drop_held_object()
		else:
			dropped(pickup)


# Coloca la mano en el asa (ver la descripción de la clase). GXDK ya ha puesto su pose sobre este
# cuerpo; añadir otra sobre el mismo cuerpo la sustituye, y GXDK la quita al soltar.
func _fit_hand(pickup: GXDKPickup) -> void:
	if palm_normal.is_zero_approx() or pickup.get_picked_up_grab_point():
		return
	var hand := pickup.get_xr_collision_hand()
	if not hand:
		return
	var g := global_transform.orthonormalized()
	if hand.has_method("attach_palm_to"):
		hand.call("attach_palm_to", self, g.origin, g.basis * palm_normal, g.basis * bar_axis,
			palm_clearance)
		return
	var pose := get_pickup_pose_on_handle(pickup)
	if pose == Transform3D():
		return
	# La mano, donde deja al pickup en la pose. Se usa la posición del pickup en la mano y no su
	# pose global: GXDK ya ha movido la mano a su propio agarre.
	var pickup_in_hand := hand.global_transform.affine_inverse() * pickup.global_transform
	var offset := global_transform.affine_inverse() * pose * pickup_in_hand.affine_inverse()
	hand.add_target_override(self, 1, offset)
#endregion
