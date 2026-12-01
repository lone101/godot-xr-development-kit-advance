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

## Headless test that GXDK grabbables fall asleep (KIT-09, fork issues #6 and #7), with the GXDK
## hand ([code]GXDK_HANDS[/code]) and a fake controller. A box with [GXDKGrabPoint] has to fall
## asleep:[br]
## 1. after grabbing and releasing it;[br]
## 2. after a [GXDKSnapZone] releases it;[br]
## 3. with the hand still 2 cm away, without grabbing it.[br]
## It also checks the configuration warning of [GXDKGrabPoint] and [GXDKRigidBodyBehaviour] with
## [member RigidBody3D.can_sleep] off, and that [GXDKPhysicsMonitor] counts the awake, asleep,
## frozen and unable-to-sleep bodies correctly, and the [PhysicalBone3D]s of a simulated ragdoll
## (not those of one that is not simulated) while it falls asleep.
## Usage: [code]res://tests/test_physics_sleep.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
## Centre of the table's top face.
const TABLE := Vector3(0.2, 0.75, -0.45)
const IDLE := Vector3(0.2, 1.0, -0.1)
const BOX := Vector3(0.1, 0.12, 0.1)
## Physics frames to wait for a body to fall asleep (6 s at 60 Hz).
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
	await _test_monitor_bones()
	Bench.finish(get_tree(), "physics_sleep", _failures)


# Configuration warning with can_sleep off.
func _test_warnings() -> void:
	var body := RigidBody3D.new()
	var point := GXDKGrabPoint.new()
	var behaviour := GXDKRigidBodyBehaviour.new()
	body.add_child(point)
	body.add_child(behaviour)
	if not point._get_configuration_warnings().is_empty() \
			or not behaviour._get_configuration_warnings().is_empty():
		_failures.append("warnings with can_sleep on")
	body.can_sleep = false
	if point._get_configuration_warnings().is_empty():
		_failures.append("GXDKGrabPoint does not warn about can_sleep off")
	if behaviour._get_configuration_warnings().is_empty():
		_failures.append("GXDKRigidBodyBehaviour does not warn about can_sleep off")
	body.free()


# 1. Grab and release.
func _test_released() -> void:
	var box := _make_box()
	box.global_position = TABLE
	await _hold(20, Transform3D(Basis(), IDLE), 0.0)
	var pose := await _grab(box.global_position + Vector3(0, BOX.y * 0.5, 0))
	if GXDKPickup.picked_up_by(box) == null:
		_failures.append("release: the box is not grabbed")
	# Lifts it 5 cm, releases it and moves the hand away.
	var lifted := Transform3D(pose.basis, pose.origin + Vector3(0, 0.05, 0))
	await _hold(20, lifted, 1.0)
	await _hold(5, lifted, 0.0)
	await _hold(20, Transform3D(Basis(), IDLE), 0.0)
	await _expect_sleep(box, "after releasing it")
	box.queue_free()


# 2. Leaving a GXDKSnapZone.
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
		_failures.append("snap: the zone does not freeze the box")
	zone.release_captured_body()
	zone.enabled = false
	await _expect_sleep(box, "after leaving a GXDKSnapZone")
	zone.queue_free()
	box.queue_free()


# 3. Hand still next to it, without grabbing it.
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
	await _expect_sleep(box, "with the hand still next to it", pose)
	await _hold(20, Transform3D(Basis(), IDLE), 0.0)
	box.queue_free()


# GXDKPhysicsMonitor: one body of each kind.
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
	# The one that cannot sleep, afterwards: with Godot Physics it keeps the others on the table
	# awake.
	var awake := _make_box(root)
	awake.can_sleep = false
	awake.global_position = TABLE + Vector3(0.25, 0, 0)
	var monitor := GXDKPhysicsMonitor.new()
	monitor.root_path = root.get_path()
	add_child(monitor)
	var counts := monitor.update_counts()
	var expected := {"total": 3, "awake": 1, "sleeping": 1, "frozen": 1, "cannot_sleep": 1,
		"bones_total": 0, "bones_awake": 0, "bones_sleeping": 0}
	if counts != expected:
		_failures.append("monitor: %s (expected %s)" % [counts, expected])
	if Performance.get_custom_monitor(&"GXDK/rigid_bodies_awake") != 1:
		_failures.append("monitor: the performance monitor does not give 1 awake")
	print("monitor: ", counts)
	monitor.queue_free()
	root.queue_free()


# GXDKPhysicsMonitor with ragdolls: three simulated PhysicalBone3Ds on the table and two more of a
# skeleton that is not simulated.
func _test_monitor_bones() -> void:
	var root := Node3D.new()
	add_child(root)
	var ragdoll := _make_ragdoll(root, 3, TABLE + Vector3(-0.25, BOX.y * 0.5 + 0.02, 0))
	_make_ragdoll(root, 2, TABLE + Vector3(-0.25, 0.4, 0.1))
	var monitor := GXDKPhysicsMonitor.new()
	monitor.root_path = root.get_path()
	add_child(monitor)
	await get_tree().physics_frame
	var before := monitor.update_counts()
	var sim := ragdoll.get_child(0) as PhysicalBoneSimulator3D
	sim.physical_bones_start_simulation()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var started := monitor.update_counts()
	var asleep := started
	var frames := 0
	while frames < SLEEP_FRAMES:
		await get_tree().physics_frame
		frames += 1
		asleep = monitor.update_counts()
		if asleep.bones_sleeping == 3:
			break
	var perf: Variant = Performance.get_custom_monitor(&"GXDK/physical_bones_sleeping")
	sim.physical_bones_stop_simulation()
	await get_tree().physics_frame
	var stopped := monitor.update_counts()
	print("monitor bones: before %d, started %d (%d awake), asleep in %d frames %d/%d, stopped %d"
		% [before.bones_total, started.bones_total, started.bones_awake, frames,
		asleep.bones_sleeping, asleep.bones_total, stopped.bones_total])
	if before.bones_total != 0:
		_failures.append("monitor bones: %d counted before simulating" % before.bones_total)
	if started.bones_total != 3 or started.bones_awake != 3:
		_failures.append("monitor bones: simulating gives %d (%d awake), expected 3 awake"
			% [started.bones_total, started.bones_awake])
	if asleep.bones_sleeping != 3 or asleep.bones_awake != 0:
		_failures.append("monitor bones: the ragdoll does not fall asleep (%d of 3 in %d frames)"
			% [asleep.bones_sleeping, frames])
	if perf != 3:
		_failures.append("monitor bones: the performance monitor gives %s sleeping" % perf)
	if stopped.bones_total != 0:
		_failures.append("monitor bones: %d counted after stopping" % stopped.bones_total)
	for key: String in GXDKPhysicsMonitor.RIGID_KEYS:
		if asleep[key] != 0:
			_failures.append("monitor bones: the bones count as rigid bodies (%s)" % key)
	monitor.queue_free()
	root.queue_free()


# Skeleton of [param count] separate bones with a PhysicalBone3D box each, 15 cm apart along X,
# not simulating yet. Child 0: the PhysicalBoneSimulator3D.
func _make_ragdoll(parent: Node, count: int, pos: Vector3) -> Skeleton3D:
	var skel := Skeleton3D.new()
	var sim := PhysicalBoneSimulator3D.new()
	skel.add_child(sim)
	for i in count:
		var bone_name := "Bone%d" % i
		skel.add_bone(bone_name)
		skel.set_bone_rest(i, Transform3D(Basis(), Vector3(0.15 * i, 0, 0)))
		skel.set_bone_pose(i, skel.get_bone_rest(i))
		var bone := PhysicalBone3D.new()
		bone.bone_name = bone_name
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
	parent.add_child(skel)
	skel.global_position = pos
	return skel


func _expect_sleep(body: RigidBody3D, label: String, pose := Transform3D(Basis(), IDLE)) -> void:
	for i in SLEEP_FRAMES:
		if body.sleeping:
			print("%s: asleep in %d frames" % [label, i])
			return
		await _hold(1, pose, 0.0)
	_failures.append("%s: the box does not fall asleep in %d frames (speed %.4f m/s)"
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


## Takes the hand in front of the box centred at [param center] (palm towards it) and presses the
## grip. Returns the controller pose when it grabs it.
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
