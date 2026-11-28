#-------------------------------------------------------------------------------
# test_pickup_bodies.gd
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

## Prueba sin casco de lo que [GXDKPickup] hace con los cuerpos que coge, con la mano de GXDK
## ([code]GXDK_HANDS[/code]) y un mando falso:[br]
## - [b]Excepción de colisión de un objeto liberado[/b] (parche P6): se coge una caja, se suelta
##   junto a la mano (sigue siendo excepción de colisión del jugador) y se libera, con
##   [method Node.queue_free] y con [method Object.free]. Falla si el [CharacterBody3D] o la mano se
##   quedan con una excepción nula o si el motor avisa de un cuerpo nulo
##   ([code]body_get_object_instance_id[/code]) con [method Node.queue_free].[br]
## - [b]Giro de lo que se coge[/b] (parche P7): se coge una caja rígida y un [PhysicalBone3D]
##   (un hueso con su [PhysicalBoneSimulator3D], simulando), se levantan y el mando gira 60° sobre
##   la vertical. Falla si alguno no se coge o si gira menos de 45° o más de 75°; antes de P7 el
##   [PhysicalBone3D] no giraba.
## - [b]Poses de dedos en los overrides de destino[/b] (parche P8): con poses propias en la mano,
##   se coge una caja con un [GXDKGrabPoint] que trae las suyas, se actualiza el override del objeto
##   sin poses, se añade otro de más prioridad con otras y se quita, y se suelta. Falla si las poses
##   que aplica la mano ([method GXDKCollisionHand.get_current_finger_poses] y su
##   [GXDKFingerPosesModifier3D]) no son las esperadas en cada paso o si cambian las propias.
## Uso: [code]res://tests/test_pickup_bodies.tscn[/code]

## Cuenta los errores del motor que hablan de un cuerpo nulo.
class NullBodyLogger extends Logger:
	var count: int = 0

	func _log_error(function: String, _file: String, _line: int, code: String, rationale: String,
			_editor_notify: bool, _error_type: int,
			_script_backtraces: Array[ScriptBacktrace]) -> void:
		var text := "%s %s %s" % [function, code, rationale]
		if "body_get_object_instance_id" in text or "\"body\" is null" in text \
				or "get_rid" in text:
			count += 1


const Bench := preload("res://tests/gxdk_test_bench.gd")
## Centro de la cara de arriba de la mesa.
const TABLE := Vector3(0.2, 0.75, -0.45)
const IDLE := Vector3(0.2, 1.0, -0.1)
const BOX := Vector3(0.1, 0.12, 0.1)
## Giro del mando con lo cogido, y lo que se admite de diferencia.
const TURN_DEG := 60.0
const TURN_TOLERANCE_DEG := 15.0
const POSES := "res://addons/godot-xr-development-kit/body/poses/"

var _tracker: XRControllerTracker
var _origin: Node3D
var _player: PhysicsBody3D
var _hand: GXDKCollisionHand
var _logger := NullBodyLogger.new()
var _failures: Array[String] = []


func _ready() -> void:
	OS.add_logger(_logger)
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.35, 0.35, 0.38))
	Bench.add_box(self, TABLE - Vector3(0, 0.375, 0), Vector3(0.8, 0.75, 0.5),
		Color(0.55, 0.42, 0.3))
	Bench.desktop_camera(self)
	var player := Bench.make_player(0)
	_hand = player.get_node("XROrigin3D/RightCollisionHand") as GXDKCollisionHand
	var pickup := GXDKPickup.new()
	pickup.name = "GXDKPickup"
	pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK
	_hand.add_child(pickup)
	add_child(player)
	_player = player as PhysicsBody3D
	_origin = player.get_node("XROrigin3D")
	_tracker = Bench.add_controller_tracker(1)
	await _hold(30, Transform3D(Basis(), IDLE), 0.0)
	await _test_freed_exception(false)
	await _test_freed_exception(true)
	var box := _make_box()
	add_child(box)
	box.global_position = TABLE
	await _test_turn(box, box, "RigidBody3D")
	var ragdoll := await _make_physical_bone()
	await _test_turn(ragdoll.get_child(0).get_child(0) as PhysicsBody3D, ragdoll, "PhysicalBone3D")
	await _test_finger_poses()
	OS.remove_logger(_logger)
	Bench.finish(get_tree(), "pickup_bodies", _failures)


## Coge una caja, la suelta junto a la mano y la libera mientras sigue siendo excepción de
## colisión del jugador; con [param direct], con [method Object.free].
func _test_freed_exception(direct: bool) -> void:
	var label := "free()" if direct else "queue_free()"
	var obj := _make_box()
	add_child(obj)
	obj.global_position = TABLE
	await _hold(20, Transform3D(Basis(), IDLE), 0.0)
	var pose := await _grab(obj.global_position + Vector3(0, BOX.y * 0.5, 0))
	if GXDKPickup.picked_up_by(obj) == null:
		_failures.append("%s: no se coge la caja" % label)
		obj.queue_free()
		return
	# Suelta la caja sin apartar la mano: GXDK espera a que deje de tocarla para quitar la
	# excepción.
	await _hold(5, pose, 0.0)
	if not _player.get_collision_exceptions().has(obj):
		_failures.append("%s: la caja ya no es excepción del jugador al soltarla" % label)
	var errors := _logger.count
	if direct:
		obj.free()
	else:
		obj.queue_free()
	await _hold(30, Transform3D(Basis(), IDLE), 0.0)
	errors = _logger.count - errors
	var nulls := 0
	for body: PhysicsBody3D in [_player, _hand]:
		for e in body.get_collision_exceptions():
			if e == null:
				nulls += 1
	print("%-13s excepciones nulas: %d | errores de cuerpo nulo: %d" % [label, nulls, errors])
	if nulls > 0:
		_failures.append("%s: quedan %d excepciones nulas" % [label, nulls])
	if not direct and errors > 0:
		_failures.append("%s: %d errores de cuerpo nulo" % [label, errors])


## Poses de dedos que aplica la mano según sus overrides de destino (parche P8).
func _test_finger_poses() -> void:
	var own := load(POSES + "gxdk_fingers_relaxed.tres") as GXDKFingerPoses
	var grab := load(POSES + "gxdk_fingers_grab.tres") as GXDKFingerPoses
	var other := load(POSES + "gxdk_fingers_closed.tres") as GXDKFingerPoses
	_hand.finger_poses = own
	_check_poses("con poses propias", own)
	var box := _make_box()
	var point := GXDKGrabPoint.new()
	point.name = "GrabPoint"
	point.finger_poses = grab
	point.transform = Transform3D(_palm_toward(Vector3.FORWARD, Vector3.UP),
		Vector3(0, BOX.y * 0.5, BOX.z * 0.5 + 0.045))
	box.add_child(point)
	add_child(box)
	box.global_position = TABLE
	await _hold(20, Transform3D(Basis(), IDLE), 0.0)
	var pose := await _grab(box.global_position + Vector3(0, BOX.y * 0.5, 0))
	if GXDKPickup.picked_up_by(box) == null:
		_failures.append("poses: no se coge la caja")
	else:
		_check_poses("cogida por el GXDKGrabPoint", grab)
		# Como hacen GXDKHandle y body/: mover el override del objeto sin pasar poses.
		_hand.add_target_override(box, 1, _hand.get("_target_offset") as Transform3D)
		_check_poses("override del objeto actualizado sin poses", grab)
		var anchor := Node3D.new()
		add_child(anchor)
		anchor.global_transform = _hand.global_transform
		_hand.add_target_override(anchor, 2, Transform3D(), other)
		_check_poses("override de más prioridad con otras poses", other)
		_hand.remove_target_override(anchor)
		anchor.queue_free()
		_check_poses("sin el override de más prioridad", grab)
		await _hold(10, pose, 0.0)
		_check_poses("soltada", own)
	if _hand.finger_poses != own:
		_failures.append("poses: cambian las poses propias de la mano")
	_hand.finger_poses = null
	await _hold(30, Transform3D(Basis(), IDLE), 0.0)
	box.queue_free()
	await get_tree().physics_frame


## Comprueba que la mano aplica [param expected] (en [method
## GXDKCollisionHand.get_current_finger_poses] y en su [GXDKFingerPosesModifier3D]).
func _check_poses(step: String, expected: GXDKFingerPoses) -> void:
	var current := _hand.get_current_finger_poses()
	var modifier := _hand.get("_finger_pose_modifier") as GXDKFingerPosesModifier3D
	var applied: GXDKFingerPoses = modifier.finger_poses if modifier else null
	print("poses %-44s %s / modificador %s" % [step + ":", _pose_name(current),
		_pose_name(applied)])
	if current != expected or applied != expected:
		_failures.append("poses %s: %s y %s en vez de %s" % [step, _pose_name(current),
			_pose_name(applied), _pose_name(expected)])


func _pose_name(poses: GXDKFingerPoses) -> String:
	return poses.resource_path.get_file().get_basename() if poses else "ninguna"


## Coge [param body], lo levanta y gira el mando [constant TURN_DEG] grados sobre la vertical;
## luego lo suelta y libera [param root].
func _test_turn(body: PhysicsBody3D, root: Node, label: String) -> void:
	await _hold(20, Transform3D(Basis(), IDLE), 0.0)
	var pose := await _grab((body.get_child(0) as Node3D).global_position)
	if GXDKPickup.picked_up_by(body) == null:
		_failures.append("%s: no se coge" % label)
		root.queue_free()
		return
	var lifted := Transform3D(pose.basis, pose.origin + Vector3(0, 0.15, 0))
	for i in 15:
		await _hold(1, pose.interpolate_with(lifted, (i + 1) / 15.0), 1.0)
	await _hold(15, lifted, 1.0)
	var b0 := body.global_basis.orthonormalized()
	var p0 := body.global_position
	for i in 30:
		var turn := Basis(Vector3.UP, deg_to_rad(TURN_DEG) * (i + 1) / 30.0)
		await _hold(1, Transform3D(turn * lifted.basis, lifted.origin), 1.0)
	var turned := Transform3D(Basis(Vector3.UP, deg_to_rad(TURN_DEG)) * lifted.basis, lifted.origin)
	await _hold(30, turned, 1.0)
	var delta := body.global_basis.orthonormalized() * b0.inverse()
	var angle := rad_to_deg(delta.get_rotation_quaternion().get_angle())
	var up := rad_to_deg(delta.get_rotation_quaternion().get_axis().angle_to(Vector3.UP))
	print("%-14s giro %.1f° de %.0f° (eje a %.0f° de la vertical), subió %.3f m" % [label, angle,
		TURN_DEG, up, body.global_position.y - p0.y + 0.15])
	if absf(angle - TURN_DEG) > TURN_TOLERANCE_DEG:
		_failures.append("%s: gira %.1f° con el mando a %.0f°" % [label, angle, TURN_DEG])
	await _hold(10, turned, 0.0)
	await _hold(30, Transform3D(Basis(), IDLE), 0.0)
	root.queue_free()
	await get_tree().physics_frame


## [Skeleton3D] de un hueso con un [PhysicalBone3D] de [constant BOX] ya simulando, sobre la
## mesa. Devuelve el esqueleto (hijo 0: el simulador; su hijo 0: el hueso físico).
func _make_physical_bone() -> Skeleton3D:
	var skel := Skeleton3D.new()
	skel.name = "Ragdoll"
	skel.add_bone("Root")
	var sim := PhysicalBoneSimulator3D.new()
	sim.name = "Simulator"
	skel.add_child(sim)
	var bone := PhysicalBone3D.new()
	bone.name = "RootBone"
	bone.bone_name = "Root"
	bone.collision_layer = 3
	bone.collision_mask = 3
	bone.mass = 0.4
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = BOX
	cs.shape = shape
	bone.add_child(cs)
	bone.add_child(Bench.box_mesh(BOX, Color(0.8, 0.5, 0.3)))
	sim.add_child(bone)
	add_child(skel)
	skel.global_position = TABLE + Vector3(0, BOX.y * 0.5, 0)
	await get_tree().physics_frame
	sim.physical_bones_start_simulation()
	return skel


## Caja rígida cogible de [constant BOX], apoyada por su base.
func _make_box() -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = "Box"
	body.collision_layer = 3
	body.collision_mask = 3
	body.mass = 0.4
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = BOX
	cs.shape = box
	cs.position.y = BOX.y * 0.5
	body.add_child(cs)
	var mesh := Bench.box_mesh(BOX, Color(0.3, 0.5, 0.8))
	mesh.position.y = BOX.y * 0.5
	body.add_child(mesh)
	return body


## Lleva la mano por delante de la caja de centro [param center] (palma hacia ella) y aprieta el
## agarre. Devuelve la pose del mando al cogerla.
func _grab(center: Vector3) -> Transform3D:
	var pose := Transform3D(_palm_toward(Vector3.FORWARD, Vector3.UP),
		center + Vector3(0, 0, BOX.z * 0.5 + 0.045))
	# Se acerca despacio desde 15 cm (de golpe, la mano física empuja el objeto).
	var far := Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.15))
	await _hold(20, far, 0.0)
	for i in 20:
		await _hold(1, far.interpolate_with(pose, (i + 1) / 20.0), 0.0)
	await _hold(10, pose, 0.0)
	await _hold(25, pose, 1.0)
	return pose


## Giro del mando derecho con la palma (su -X) mirando a [param dir] y los dedos hacia
## [param up].
func _palm_toward(dir: Vector3, up: Vector3) -> Basis:
	var x := -dir.normalized()
	var y := (up - x * x.dot(up)).normalized()
	return Basis(x, y, x.cross(y))


## [param pose] del mando en el mundo y [param grip] durante [param frames] frames de física.
func _hold(frames: int, pose: Transform3D, grip: float) -> void:
	for i in frames:
		Bench.set_grip_pose(_tracker, _origin, pose)
		_tracker.set_input(&"grip", grip)
		_tracker.set_input(&"grip_click", grip > 0.5)
		await get_tree().physics_frame
