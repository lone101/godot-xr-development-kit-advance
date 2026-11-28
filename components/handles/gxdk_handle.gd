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
## [b]No hace trepar ni lanza al jugador.[/b] GXDK coge los [StaticBody3D] y los cuerpos
## congelados como agarraderas estáticas: mueve al jugador en vez del objeto. Este cuerpo resuelve
## el agarre él mismo ([code]_xr_custom_pickup_handler[/code] devuelve siempre true), así que GXDK
## no aplica esa lógica, ni con la pieza bloqueada ([member GXDKHandleJoint.locked]) ni en un
## límite. Para trepar, usa un [StaticBody3D] normal.[br][br]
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
## capa 19 a la [member GXDKPickup.collision_mask] de las manos. Viene de
## [code]TiradorAgarrable[/code] del juego [i]the game[/i].

## Se emite al coger el asa.
signal grabbed(pickup: GXDKPickup)
## Se emite al soltar el asa (también si se suelta por alejarse, ver [member release_distance]).
signal released(pickup: GXDKPickup)

## Capa de física por defecto de las asas (la 19, [constant GXDKPhysicsLayers.HANDLE]).
const DEFAULT_LAYER := GXDKPhysicsLayers.HANDLE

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
#endregion


#region Private variables
var _pickups: Array[GXDKPickup] = []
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
	var j := get_joint()
	if j:
		j.begin_drag(self, pickup)
	grabbed.emit(pickup)


## Lo llama [GXDKPickup] en cada frame de física mientras sujeta el asa. Devuelve siempre true: el
## agarre lo resuelve el asa y GXDK no mueve al jugador (no trepa) ni empuja nada.
func _xr_custom_pickup_handler(pickup: GXDKPickup, _delta: float,
		controller_target: Transform3D, _global_target: Transform3D) -> bool:
	if release_distance > 0.0:
		var hand := pickup.get_xr_collision_hand()
		var held_at := hand.global_position if hand else global_position
		if held_at.distance_to(controller_target.origin) > release_distance:
			pickup.drop_held_object()
			return true
	var j := get_joint()
	if j:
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
	released.emit(pickup)
#endregion


#region Private functions
func _init() -> void:
	collision_layer = DEFAULT_LAYER
	collision_mask = 0


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if find_children("*", "CollisionShape3D", false, false).is_empty() \
			and find_children("*", "CollisionPolygon3D", false, false).is_empty():
		warnings.append("Add a CollisionShape3D so GXDKPickup can find this handle.")
	if not get_joint():
		warnings.append("No GXDKHandleJoint ancestor: this handle won't move anything.")
	return warnings


func _exit_tree() -> void:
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
