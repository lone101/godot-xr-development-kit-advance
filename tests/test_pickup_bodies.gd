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

## Headless test of what [GXDKPickup] does with the bodies it grabs, with the GXDK hand
## ([code]GXDK_HANDS[/code]) and a fake controller:[br]
## - [b]Collision exception of a freed object[/b] (patch P6): a box is grabbed, dropped next to the
##   hand (it is still a collision exception of the player) and freed, with
##   [method Node.queue_free] and with [method Object.free]. It fails if the [CharacterBody3D] or
## the
##   hand keep a null exception or if the engine warns about a null body
##   ([code]body_get_object_instance_id[/code]) with [method Node.queue_free].[br]
## - [b]Turning what is grabbed[/b] (patch P7): a rigid box and a [PhysicalBone3D] (a bone with its
##   [PhysicalBoneSimulator3D], simulating) are grabbed, lifted and the controller turns 60° about
##   the vertical. It fails if either is not grabbed or turns less than 45° or more than 75°; before
##   P7 the [PhysicalBone3D] did not turn.
## - [b]Finger poses in the destination overrides[/b] (patch P8): with the hand's own poses, a box
##   with a [GXDKGrabPoint] that brings its own is grabbed, the object's override is updated without
##   poses, another one of higher priority with other poses is added and removed, and it is
##   released. It fails if the poses the hand applies
##   ([method GXDKCollisionHand.get_current_finger_poses] and its [GXDKFingerPosesModifier3D]) are
##   not the expected ones at each step or if its own change.[br]
## - [b]Nodes that are not [Node3D] under the hand[/b] (patch P33): a [Control] (a screen hanging
##   from the hand) and a [Node3D] with a [Timer] are placed before the [GXDKPickup]. It fails if
##   [method GXDKPickup.get_pickup] does not find it or if it reports a script error.
## Usage: [code]res://tests/test_pickup_bodies.tscn[/code]

## Counts the engine errors that talk about a null body.
class NullBodyLogger extends Logger:
	var count: int = 0
	## Errors of [method GXDKPickup.get_pickup] with a child that is not a [Node3D].
	var invalid_type: int = 0

	func _log_error(function: String, _file: String, _line: int, code: String, rationale: String,
			_editor_notify: bool, _error_type: int,
			_script_backtraces: Array[ScriptBacktrace]) -> void:
		var text := "%s %s %s" % [function, code, rationale]
		if "Invalid type" in text and "'get_pickup'" in text:
			invalid_type += 1
		if "body_get_object_instance_id" in text or "\"body\" is null" in text \
				or "get_rid" in text:
			count += 1


const Bench := preload("res://tests/gxdk_test_bench.gd")
## Centre of the table's top face.
const TABLE := Vector3(0.2, 0.75, -0.45)
const IDLE := Vector3(0.2, 1.0, -0.1)
const BOX := Vector3(0.1, 0.12, 0.1)
## Controller turn with the grabbed object, and the allowed difference.
const TURN_DEG := 60.0
const TURN_TOLERANCE_DEG := 15.0
const POSES := "res://addons/gxdk_advance/body/poses/"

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
	_test_non_3d_children()
	OS.remove_logger(_logger)
	Bench.finish(get_tree(), "pickup_bodies", _failures)


## Grabs a box, drops it next to the hand and frees it while it is still a collision exception of
## the player; with [param direct], with [method Object.free].
func _test_freed_exception(direct: bool) -> void:
	var label := "free()" if direct else "queue_free()"
	var obj := _make_box()
	add_child(obj)
	obj.global_position = TABLE
	await _hold(20, Transform3D(Basis(), IDLE), 0.0)
	var pose := await _grab(obj.global_position + Vector3(0, BOX.y * 0.5, 0))
	if GXDKPickup.picked_up_by(obj) == null:
		_failures.append("%s: the box is not grabbed" % label)
		obj.queue_free()
		return
	# Drops the box without moving the hand away: GXDK waits for it to stop touching to remove the
	# exception.
	await _hold(5, pose, 0.0)
	if not _player.get_collision_exceptions().has(obj):
		_failures.append("%s: the box is no longer an exception of the player when dropped" % label)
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
	print("%-13s null exceptions: %d | null body errors: %d" % [label, nulls, errors])
	if nulls > 0:
		_failures.append("%s: quedan %d excepciones nulas" % [label, nulls])
	if not direct and errors > 0:
		_failures.append("%s: %d null body errors" % [label, errors])


## Finger poses the hand applies according to its destination overrides (patch P8).
func _test_finger_poses() -> void:
	var own := load(POSES + "gxdk_fingers_relaxed.tres") as GXDKFingerPoses
	var grab := load(POSES + "gxdk_fingers_grab.tres") as GXDKFingerPoses
	var other := load(POSES + "gxdk_fingers_closed.tres") as GXDKFingerPoses
	_hand.finger_poses = own
	_check_poses("with its own poses", own)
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
		_failures.append("poses: the box is not grabbed")
	else:
		_check_poses("grabbed by the GXDKGrabPoint", grab)
		# As GXDKHandle and body/ do: move the object's override without passing poses.
		_hand.add_target_override(box, 1, _hand.get("_target_offset") as Transform3D)
		_check_poses("object override updated without poses", grab)
		var anchor := Node3D.new()
		add_child(anchor)
		anchor.global_transform = _hand.global_transform
		_hand.add_target_override(anchor, 2, Transform3D(), other)
		_check_poses("higher priority override with other poses", other)
		# Updated with p_keep_finger_poses off: its poses go, the grab's come back.
		_hand.add_target_override(anchor, 2, Transform3D(), null, null, false)
		_check_poses("higher priority override without its poses", grab)
		_hand.remove_target_override(anchor)
		anchor.queue_free()
		_check_poses("without the higher priority override", grab)
		await _hold(10, pose, 0.0)
		_check_poses("released", own)
	if _hand.finger_poses != own:
		_failures.append("poses: the hand's own poses change")
	_hand.finger_poses = null
	await _hold(30, Transform3D(Basis(), IDLE), 0.0)
	box.queue_free()
	await get_tree().physics_frame


## [method GXDKPickup.get_pickup] walks past children that are not [Node3D] (patch P33): a
## [Control] directly under the hand and a [Timer] inside a [Node3D], both before the pickup.
func _test_non_3d_children() -> void:
	var expected := GXDKPickup.get_pickup(_hand)
	var screen := Control.new()
	screen.name = "Screen"
	_hand.add_child(screen)
	_hand.move_child(screen, 0)
	var holder := Node3D.new()
	holder.name = "Holder"
	holder.add_child(Timer.new())
	_hand.add_child(holder)
	_hand.move_child(holder, 1)
	var errors := _logger.invalid_type
	var found := GXDKPickup.get_pickup(_hand)
	errors = _logger.invalid_type - errors
	print("non-3D children: pickup %s, %d type errors" % [found, errors])
	if expected == null or found != expected:
		_failures.append("non-3D children: get_pickup() gives %s instead of %s" % [found, expected])
	if errors > 0:
		_failures.append("non-3D children: %d type errors in get_pickup()" % errors)
	screen.free()
	holder.free()


## Checks that the hand applies [param expected] (in [method
## GXDKCollisionHand.get_current_finger_poses] and in its [GXDKFingerPosesModifier3D]).
func _check_poses(step: String, expected: GXDKFingerPoses) -> void:
	var current := _hand.get_current_finger_poses()
	var modifier := _hand.get("_finger_pose_modifier") as GXDKFingerPosesModifier3D
	var applied: GXDKFingerPoses = modifier.finger_poses if modifier else null
	print("poses %-44s %s / modificador %s" % [step + ":", _pose_name(current),
		_pose_name(applied)])
	if current != expected or applied != expected:
		_failures.append("poses %s: %s and %s instead of %s" % [step, _pose_name(current),
			_pose_name(applied), _pose_name(expected)])


func _pose_name(poses: GXDKFingerPoses) -> String:
	return poses.resource_path.get_file().get_basename() if poses else "none"


## Grabs [param body], lifts it and turns the controller [constant TURN_DEG] degrees about the
## vertical; then releases it and frees [param root].
func _test_turn(body: PhysicsBody3D, root: Node, label: String) -> void:
	await _hold(20, Transform3D(Basis(), IDLE), 0.0)
	var pose := await _grab((body.get_child(0) as Node3D).global_position)
	if GXDKPickup.picked_up_by(body) == null:
		_failures.append("%s: not grabbed" % label)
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
	print("%-14s turn %.1f° of %.0f° (axis %.0f° from the vertical), rose %.3f m" % [label, angle,
		TURN_DEG, up, body.global_position.y - p0.y + 0.15])
	if absf(angle - TURN_DEG) > TURN_TOLERANCE_DEG:
		_failures.append("%s: turns %.1f° with the controller at %.0f°" % [label, angle, TURN_DEG])
	await _hold(10, turned, 0.0)
	await _hold(30, Transform3D(Basis(), IDLE), 0.0)
	root.queue_free()
	await get_tree().physics_frame


## [Skeleton3D] of one bone with a [PhysicalBone3D] of [constant BOX] already simulating, on the
## table. Returns the skeleton (child 0: the simulator; its child 0: the physical bone).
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


## Grabbable rigid box of [constant BOX], resting on its base.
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


## Takes the hand in front of the box centred at [param center] (palm towards it) and presses the
## grip. Returns the controller pose when it grabs it.
func _grab(center: Vector3) -> Transform3D:
	var pose := Transform3D(_palm_toward(Vector3.FORWARD, Vector3.UP),
		center + Vector3(0, 0, BOX.z * 0.5 + 0.045))
	# It approaches slowly from 15 cm (all at once, the physical hand pushes the object).
	var far := Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.15))
	await _hold(20, far, 0.0)
	for i in 20:
		await _hold(1, far.interpolate_with(pose, (i + 1) / 20.0), 0.0)
	await _hold(10, pose, 0.0)
	await _hold(25, pose, 1.0)
	return pose


## Turn of the right controller with the palm (its -X) facing [param dir] and the fingers towards
## [param up].
func _palm_toward(dir: Vector3, up: Vector3) -> Basis:
	var x := -dir.normalized()
	var y := (up - x * x.dot(up)).normalized()
	return Basis(x, y, x.cross(y))


## [param pose] of the controller in the world and [param grip] for [param frames] physics frames.
func _hold(frames: int, pose: Transform3D, grip: float) -> void:
	for i in frames:
		Bench.set_grip_pose(_tracker, _origin, pose)
		_tracker.set_input(&"grip", grip)
		_tracker.set_input(&"grip_click", grip > 0.5)
		await get_tree().physics_frame
