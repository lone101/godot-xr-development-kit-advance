#-------------------------------------------------------------------------------
# test_physics_sleep.gd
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

## Prueba sin casco de que los agarrables de GXDK se duermen (KIT-09, issues #6 y #7 del fork),
## con la mano de GXDK ([code]GXDK_HANDS[/code]) y un mando falso. Una caja con [GXDKGrabPoint]
## tiene que dormirse:[br]
## 1. después de cogerla y soltarla;[br]
## 2. después de que la suelte un [GXDKSnapZone];[br]
## 3. con la mano quieta a 2 cm, sin cogerla.[br]
## También comprueba el aviso de configuración de [GXDKGrabPoint] y de [GXDKRigidBodyBehaviour]
## con [member RigidBody3D.can_sleep] apagado, y que [GXDKPhysicsMonitor] cuenta bien los cuerpos
## despiertos, dormidos, congelados y que no se pueden dormir.
## Uso: [code]res://tests/test_physics_sleep.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
## Centro de la cara de arriba de la mesa.
const TABLE := Vector3(0.2, 0.75, -0.45)
const IDLE := Vector3(0.2, 1.0, -0.1)
const BOX := Vector3(0.1, 0.12, 0.1)
## Frames de física que se espera a que un cuerpo se duerma (6 s a 60 Hz).
const SLEEP_FRAMES := 360

var _tracker: XRControllerTracker
var _origin: Node3D
var _hand: GXDKCollisionHand
var _failures: Array[String] = []


func _ready() -> void:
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
	_origin = player.get_node("XROrigin3D")
	_tracker = Bench.add_controller_tracker(1)
	await _hold(30, Transform3D(Basis(), IDLE), 0.0)
	_test_warnings()
	await _test_released()
	await _test_snap_zone()
	await _test_hand_nearby()
	await _test_monitor()
	Bench.finish(get_tree(), "physics_sleep", _failures)


# Aviso de configuración con can_sleep apagado.
func _test_warnings() -> void:
	var body := RigidBody3D.new()
	var point := GXDKGrabPoint.new()
	var behaviour := GXDKRigidBodyBehaviour.new()
	body.add_child(point)
	body.add_child(behaviour)
	if not point._get_configuration_warnings().is_empty() \
			or not behaviour._get_configuration_warnings().is_empty():
		_failures.append("avisos con can_sleep encendido")
	body.can_sleep = false
	if point._get_configuration_warnings().is_empty():
		_failures.append("GXDKGrabPoint no avisa de can_sleep apagado")
	if behaviour._get_configuration_warnings().is_empty():
		_failures.append("GXDKRigidBodyBehaviour no avisa de can_sleep apagado")
	body.free()


# 1. Coger y soltar.
func _test_released() -> void:
	var box := _make_box()
	box.global_position = TABLE
	await _hold(20, Transform3D(Basis(), IDLE), 0.0)
	var pose := await _grab(box.global_position + Vector3(0, BOX.y * 0.5, 0))
	if GXDKPickup.picked_up_by(box) == null:
		_failures.append("soltar: no se coge la caja")
	# La levanta 5 cm, la suelta y aparta la mano.
	var lifted := Transform3D(pose.basis, pose.origin + Vector3(0, 0.05, 0))
	await _hold(20, lifted, 1.0)
	await _hold(5, lifted, 0.0)
	await _hold(20, Transform3D(Basis(), IDLE), 0.0)
	await _expect_sleep(box, "tras soltarla")
	box.queue_free()


# 2. Salir de un GXDKSnapZone.
func _test_snap_zone() -> void:
	var box := _make_box()
	box.global_position = TABLE + Vector3(0, 0.2, 0)
	var zone := GXDKSnapZone.new()
	add_child(zone)
	zone.global_position = TABLE + Vector3(0, 0.2, 0)
	await _hold(10, Transform3D(Basis(), IDLE), 0.0)
	zone.capture_node(box)
	await _hold(30, Transform3D(Basis(), IDLE), 0.0)
	if not box.freeze:
		_failures.append("snap: la zona no congela la caja")
	zone.release_captured_body()
	zone.enabled = false
	await _expect_sleep(box, "tras salir de un GXDKSnapZone")
	zone.queue_free()
	box.queue_free()


# 3. Mano quieta al lado, sin cogerla.
func _test_hand_nearby() -> void:
	var box := _make_box()
	box.global_position = TABLE
	await _hold(10, Transform3D(Basis(), IDLE), 0.0)
	var center := box.global_position + Vector3(0, BOX.y * 0.5, 0)
	var pose := Transform3D(_palm_toward(Vector3.FORWARD, Vector3.UP),
		center + Vector3(0, 0, BOX.z * 0.5 + 0.065))
	var far := Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.15))
	await _hold(20, far, 0.0)
	for i in 20:
		await _hold(1, far.interpolate_with(pose, (i + 1) / 20.0), 0.0)
	await _expect_sleep(box, "con la mano quieta al lado", pose)
	await _hold(20, Transform3D(Basis(), IDLE), 0.0)
	box.queue_free()


# GXDKPhysicsMonitor: un cuerpo de cada tipo.
func _test_monitor() -> void:
	await _hold(5, Transform3D(Basis(), IDLE), 0.0)
	var root := Node3D.new()
	add_child(root)
	var asleep := _make_box(root)
	asleep.global_position = TABLE
	var frozen := _make_box(root)
	frozen.freeze = true
	frozen.global_position = TABLE + Vector3(-0.2, 0.3, 0)
	await _expect_sleep(asleep, "monitor")
	# La que no se puede dormir, después: con Godot Physics no deja dormir a las que comparten mesa.
	var awake := _make_box(root)
	awake.can_sleep = false
	awake.global_position = TABLE + Vector3(0.25, 0, 0)
	var monitor := GXDKPhysicsMonitor.new()
	monitor.root_path = root.get_path()
	add_child(monitor)
	var counts := monitor.update_counts()
	var expected := {"total": 3, "awake": 1, "sleeping": 1, "frozen": 1, "cannot_sleep": 1}
	if counts != expected:
		_failures.append("monitor: %s (se esperaba %s)" % [counts, expected])
	if Performance.get_custom_monitor(&"GXDK/rigid_bodies_awake") != 1:
		_failures.append("monitor: el monitor de rendimiento no da 1 despierto")
	print("monitor: ", counts)
	monitor.queue_free()
	root.queue_free()


func _expect_sleep(body: RigidBody3D, label: String, pose := Transform3D(Basis(), IDLE)) -> void:
	for i in SLEEP_FRAMES:
		if body.sleeping:
			print("%s: dormida en %d frames" % [label, i])
			return
		await _hold(1, pose, 0.0)
	_failures.append("%s: la caja no se duerme en %d frames (velocidad %.4f m/s)"
		% [label, SLEEP_FRAMES, body.linear_velocity.length()])


func _make_box(parent: Node = self) -> RigidBody3D:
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
	var point := GXDKGrabPoint.new()
	point.name = "GrabPoint"
	point.left_hand = false
	point.transform = Transform3D(_palm_toward(Vector3.FORWARD, Vector3.UP),
		Vector3(0, BOX.y * 0.5, BOX.z * 0.5 + 0.045))
	body.add_child(point)
	parent.add_child(body)
	return body


## Lleva la mano por delante de la caja de centro [param center] (palma hacia ella) y aprieta el
## agarre. Devuelve la pose del mando al cogerla.
func _grab(center: Vector3) -> Transform3D:
	var pose := Transform3D(_palm_toward(Vector3.FORWARD, Vector3.UP),
		center + Vector3(0, 0, BOX.z * 0.5 + 0.045))
	var far := Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.15))
	await _hold(20, far, 0.0)
	for i in 20:
		await _hold(1, far.interpolate_with(pose, (i + 1) / 20.0), 0.0)
	await _hold(10, pose, 0.0)
	await _hold(25, pose, 1.0)
	return pose


func _palm_toward(dir: Vector3, up: Vector3) -> Basis:
	var x := -dir.normalized()
	var y := (up - x * x.dot(up)).normalized()
	return Basis(x, y, x.cross(y))


func _hold(frames: int, pose: Transform3D, grip: float) -> void:
	for i in frames:
		Bench.set_grip_pose(_tracker, _origin, pose)
		_tracker.set_input(&"grip", grip)
		_tracker.set_input(&"grip_click", grip > 0.5)
		await get_tree().physics_frame
