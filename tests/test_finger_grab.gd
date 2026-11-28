#-------------------------------------------------------------------------------
# test_finger_grab.gd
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

extends Node3D

## Prueba sin casco de cómo queda la mano del avatar al coger cosas (de
## [code]poc/colision_manos/prueba_dedos_agarre[/code] del juego, con objetos genéricos en vez de
## los de la casa): sobre una mesa, uno a uno, cajas, cilindros y una esfera con
## [GXDKShapeGrabPoint]; el mando derecho llega por delante (palma al objeto) o por arriba,
## aprieta el agarre y se mide la palma frente a la cara del objeto, cuántas falanges del avatar
## lo tocan y cuánto entra la que más, y si el objeto sigue a la mano. Falla si no se coge, si la
## palma entra en el objeto o si el objeto no sigue a la mano.
## Con carpeta (y sin [code]--headless[/code]) guarda fotos de cada agarre.
## [code]MANO_DEL_MANDO=1[/code] añade la mano que el Quest saca del mando con la palma 5 cm más
## allá y girada 90°: el resultado debe ser el mismo que sin ella.
## Uso: [code]res://tests/test_finger_grab.tscn -- [modo 1|2] [con|sin_contacto|sin_gxdk]
## [carpeta][/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
## Centro de la cara de arriba de la mesa.
const TABLE := Vector3(0.2, 0.75, -0.45)
## Nombre, forma de agarre (0 caja, 1 cilindro, 2 esfera), tamaño, caras y masa.
const OBJECTS := [
	["jar", 1, Vector3(0.10, 0.135, 0.10), 63, 0.45],
	["ball", 2, Vector3(0.056, 0.066, 0.056), 63, 0.18],
	["bottle", 1, Vector3(0.068, 0.25, 0.068), 63, 0.4],
	["mug", 1, Vector3(0.077, 0.2, 0.077), 63, 0.35],
	["book", 0, Vector3(0.145, 0.031, 0.226), 51, 0.5],
	["plush", 0, Vector3(0.21, 0.29, 0.15), 63, 0.5],
]
## Lo más que puede entrar la palma en la caja del objeto.
const MAX_PALM_DEPTH := 0.005
## Lo menos que tiene que moverse el objeto cuando la mano sube 20 cm.
const MIN_FOLLOW := 0.15
const IDLE := Vector3(0.2, 1.0, -0.1)

var _tracker: XRControllerTracker
var _controller_hand: XRHandTracker
var _origin: Node3D
var _hand: GXDKAvatarCollisionHand
var _mod: GXDKArmsModifier3D
var _folder := ""
var _camera: GXDKFreeCamera
var _failures: Array[String] = []


func _ready() -> void:
	var mode := Bench.arg_int(0, 1)
	var fingers := Bench.arg_str(1, "con")
	_folder = Bench.arg_str(2, "")
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.35, 0.35, 0.38))
	Bench.add_box(self, TABLE - Vector3(0, 0.375, 0), Vector3(0.8, 0.75, 0.5),
		Color(0.55, 0.42, 0.3))
	_camera = Bench.desktop_camera(self)
	var player := Bench.make_player(mode)
	_hand = player.get_node("XROrigin3D/RightCollisionHand") as GXDKAvatarCollisionHand
	# GXDKPickup en la mano, como lo pondría un juego (capas 2 y 19, PICKUP_MASK).
	var pickup := GXDKPickup.new()
	pickup.name = "GXDKPickup"
	pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK
	_hand.add_child(pickup)
	add_child(player)
	_origin = player.get_node("XROrigin3D")
	_tracker = Bench.add_controller_tracker(1)
	if OS.has_environment("MANO_DEL_MANDO"):
		_controller_hand = XRHandTracker.new()
		_controller_hand.name = &"/user/hand_tracker/right"
		_controller_hand.hand = XRPositionalTracker.TRACKER_HAND_RIGHT
		_controller_hand.hand_tracking_source = XRHandTracker.HAND_TRACKING_SOURCE_CONTROLLER
		_controller_hand.has_tracking_data = true
		XRServer.add_tracker(_controller_hand)
	await _hold(30, Transform3D(Basis(), IDLE), 0.0)
	var avatar := player.get_node("XROrigin3D/GXDKPlayerAvatar") as GXDKPlayerAvatar
	if avatar.get_skeleton() == null:
		Bench.finish(get_tree(), "finger_grab", ["sin esqueleto en el modo %d" % mode])
		return
	_mod = avatar.get_skeleton().get_node("GXDKArmsModifier3D") as GXDKArmsModifier3D
	_mod.fingers_touch = fingers == "con"
	_mod.copy_gxdk_fingers = fingers != "sin_gxdk"
	print("%s dedos=%s" % [Bench.MODE_NAMES[mode], fingers])
	for o: Array in OBJECTS:
		for from in ["front", "top"]:
			await _try_object(o, from)
	Bench.finish(get_tree(), "finger_grab", _failures)


## Cuerpo rígido cogible de [param o] (ver [constant OBJECTS]) con su forma y su punto de agarre.
func _make_object(o: Array) -> RigidBody3D:
	var size: Vector3 = o[2]
	var body := RigidBody3D.new()
	body.name = o[0]
	body.collision_layer = 3
	body.collision_mask = 3
	body.mass = o[4]
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position.y = size.y * 0.5
	body.add_child(cs)
	var mesh := Bench.box_mesh(size, Color(0.3, 0.5, 0.8))
	mesh.position.y = size.y * 0.5
	body.add_child(mesh)
	var grab := GXDKShapeGrabPoint.new()
	grab.name = "GrabPoint"
	grab.grab_shape = o[1]
	grab.size = size
	grab.faces = o[3]
	grab.position.y = size.y * 0.5
	body.add_child(grab)
	body.add_child(GXDKRigidBodyBehaviour.new())
	return body


func _try_object(o: Array, from: String) -> void:
	var obj := _make_object(o)
	add_child(obj)
	obj.global_position = TABLE
	await _hold(20, Transform3D(Basis(), IDLE), 0.0)
	var shape := obj.get_node("Shape") as CollisionShape3D
	var box := (shape.shape as BoxShape3D).size
	var center := shape.global_position
	# Delante: la mano a la altura del centro, por +z, con la palma hacia el objeto. Arriba: la
	# palma hacia abajo, sobre la tapa.
	var toward := Vector3.FORWARD if from == "front" else Vector3.DOWN
	var pose: Transform3D
	if from == "front":
		pose = Transform3D(_palm_toward(Vector3.FORWARD, Vector3.UP),
			center + Vector3(0, 0, box.z * 0.5 + 0.045))
	else:
		pose = Transform3D(_palm_toward(Vector3.DOWN, Vector3.FORWARD),
			center + Vector3(0, box.y * 0.5 + 0.045, 0))
	# Se acerca despacio desde 15 cm (de golpe, la mano física empuja el objeto).
	var far := Transform3D(pose.basis, pose.origin - toward * 0.15)
	await _hold(20, far, 0.0)
	for i in 20:
		await _hold(1, far.interpolate_with(pose, (i + 1) / 20.0), 0.0)
	await _hold(10, pose, 0.0)
	await _hold(25, pose, 1.0)
	var held := GXDKPickup.picked_up_by(obj) != null
	var palm := Bench.palm(_hand)
	var local := shape.global_transform.affine_inverse() * palm.origin
	var rest := box * 0.5 - local.abs()
	var depth: float = minf(rest.x, minf(rest.y, rest.z))
	var f := _measure_fingers(shape)
	var label := "%s %s" % [o[0], from]
	print("%-14s cogido=%s palma %s %.3f m | dedos tocan %d/%d, entra %.3f m (%s) | %d us" % [
		label, held, "DENTRO" if depth > 0.0 else "fuera", absf(depth), f[0], f[1], f[2], f[3],
		_mod.contact_cost_us[1]])
	if not held:
		_failures.append("%s: no se coge" % label)
	if depth > MAX_PALM_DEPTH:
		_failures.append("%s: la palma entra %.3f m" % [label, depth])
	if _folder != "" and Bench.can_capture():
		Bench.look_from(_camera, palm.origin + Vector3(0.05, 0.1, 0.3), palm.origin)
		await Bench.capture(get_tree(), _folder, "%s_%s_front" % [o[0], from])
		Bench.look_from(_camera, palm.origin + Vector3(0.3, 0.06, -0.02), palm.origin)
		await Bench.capture(get_tree(), _folder, "%s_%s_side" % [o[0], from])
	var p0 := obj.global_position
	await _hold(30, Transform3D(pose.basis, pose.origin + Vector3(0, 0.2, 0.05)), 1.0)
	var moved := obj.global_position.distance_to(p0)
	print("  el objeto se movió %.3f m con la mano (la mano 0.206 m)" % moved)
	if held and moved < MIN_FOLLOW:
		_failures.append("%s: el objeto no sigue a la mano (%.3f m)" % [label, moved])
	await _hold(20, Transform3D(Basis(), IDLE), 0.0)
	await _free_object(obj)


## Suelta y libera [param obj] sin dejarlo como excepción de colisión del jugador: GXDK quita la
## excepción del objeto soltado cuando deja de tocar la mano, y si se libera antes, el
## [CharacterBody3D] se queda con una excepción nula y [GXDKPhysicalMovementHandler] y
## [GXDKRaycastBody] fallan en cada frame (fallo del núcleo, ver el backlog).
func _free_object(obj: RigidBody3D) -> void:
	var player := _origin.get_parent() as PhysicsBody3D
	var bodies: Array[Node] = [player]
	bodies.append_array(player.find_children("*", "PhysicsBody3D", true, false))
	for i in 120:
		if not bodies.any(func(b: Node) -> bool:
				return (b as PhysicsBody3D).get_collision_exceptions().has(obj)):
			break
		await _hold(1, Transform3D(Basis(), IDLE), 0.0)
	for b: Node in bodies:
		if (b as PhysicsBody3D).get_collision_exceptions().has(obj):
			print("  %s sigue con %s como excepción de colisión: se quita a mano" % [b.name,
				obj.name])
			(b as PhysicsBody3D).remove_collision_exception_with(obj)
	obj.queue_free()
	await get_tree().physics_frame


## Falanges del avatar (las formas que lleva la mano) frente a la caja del objeto: cuántas la
## tocan (a menos de 1 cm), de cuántas, cuánto entra la que más y cuál es.
func _measure_fingers(shape: CollisionShape3D) -> Array:
	var half := (shape.shape as BoxShape3D).size * 0.5
	var to_box := shape.global_transform.affine_inverse()
	var touching := 0
	var worst := INF
	var which := -1
	var n := 0
	for c in _hand.get_children(true):
		var cs := c as CollisionShape3D
		if cs == null or not cs.name.begins_with("AvatarPhalanx") or cs.disabled:
			continue
		n += 1
		var cap := cs.shape as CapsuleShape3D
		var d := INF
		for k in 7:
			var y := lerpf(-1.0, 1.0, k / 6.0) * (cap.height * 0.5 - cap.radius)
			var q: Vector3 = (to_box * cs.global_transform * Vector3(0, y, 0)).abs() - half
			var outside := Vector3(maxf(q.x, 0), maxf(q.y, 0), maxf(q.z, 0)).length()
			d = minf(d, outside + minf(maxf(q.x, maxf(q.y, q.z)), 0.0) - cap.radius)
		if d < 0.01:
			touching += 1
		if d < worst:
			worst = d
			which = n - 1
	# Falanges en orden: pulgar, índice, corazón, anular, meñique; tres por dedo.
	var names := ["pulgar", "índice", "corazón", "anular", "meñique"]
	var phalanx := "%s%d" % [names[which / 3], which % 3 + 1] if which >= 0 else "-"
	return [touching, n, maxf(-worst, 0.0), phalanx]


## Giro del mando derecho con la palma (su -X) mirando a [param dir] y los dedos hacia
## [param up].
func _palm_toward(dir: Vector3, up: Vector3) -> Basis:
	var x := -dir.normalized()
	var y := (up - x * x.dot(up)).normalized()
	return Basis(x, y, x.cross(y))


## [param pose] en el mundo; se pasa al espacio del [XROrigin3D] en cada frame.
func _hold(frames: int, pose: Transform3D, grip: float) -> void:
	for i in frames:
		Bench.set_grip_pose(_tracker, _origin, pose)
		if _controller_hand:
			var other := pose * Transform3D(Basis(Vector3.FORWARD, PI * 0.5),
				Vector3(0.0, 0.0, -0.05))
			_controller_hand.set_pose(&"default",
				_origin.global_transform.affine_inverse() * other, Vector3(), Vector3(),
				XRPose.XR_TRACKING_CONFIDENCE_HIGH)
		_tracker.set_input(&"grip", grip)
		_tracker.set_input(&"grip_click", grip > 0.5)
		await get_tree().physics_frame
