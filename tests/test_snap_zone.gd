#-------------------------------------------------------------------------------
# test_snap_zone.gd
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

## Headless test of the [GXDKSnapZone] improvements (fork issue #26, patch P21) with the GXDK
## right hand, a fake controller and a [GXDKPickup]:[br]
## 1. [member GXDKSnapZone.initial_body]: the box is captured at the start, by its snap point.[br]
## 2. [member GXDKSnapZone.recapture_delay]: taking the box out and holding it in range neither
## pulls it nor shows the preview during the delay; a box released by code is not snapped again
## until the delay ends.[br]
## 3. [member GXDKSnapZone.show_preview]: holding the box in range shows a ghost with its mesh
## where it will snap, moving it away hides it, and releasing it in range snaps it and hides the
## ghost.
## Usage: [code]res://tests/test_snap_zone.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")

const BOX := Vector3(0.1, 0.1, 0.1)
const ZONE := Vector3(0.3, 1.0, -0.45)
const IDLE := Vector3(0.25, 1.2, -0.1)
const DELAY := 1.0

var _tracker: XRControllerTracker
var _origin: Node3D
var _pickup: GXDKPickup
var _zone: GXDKSnapZone
var _box: RigidBody3D
var _failures: Array[String] = []
# [pose, grip].
var _input := [Transform3D(Basis.looking_at(Vector3.FORWARD, Vector3.UP), IDLE), 0.0]


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.35, 0.35, 0.38))
	Bench.desktop_camera(self)
	var player := Bench.make_player(0)
	var hand := player.get_node("XROrigin3D/RightCollisionHand")
	_pickup = GXDKPickup.new()
	_pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK
	hand.add_child(_pickup)
	add_child(player)
	_origin = player.get_node("XROrigin3D")
	_tracker = XRControllerTracker.new()
	_tracker.name = &"right_hand"
	_tracker.hand = XRPositionalTracker.TRACKER_HAND_RIGHT
	_apply_input()
	XRServer.add_tracker(_tracker)
	_box = _make_box(Vector3(-0.8, 0.5, -0.8))
	_zone = GXDKSnapZone.new()
	_zone.detection_mask = GXDKPhysicsLayers.PICKABLE
	_zone.radius = 0.08
	_zone.initial_body = _box
	_zone.recapture_delay = DELAY
	_zone.show_preview = true
	add_child(_zone)
	_zone.global_position = ZONE
	await _frames(30)
	await _test_initial()
	await _test_delay_by_hand()
	await _test_preview()
	await _test_delay_by_code()
	await _test_key_and_lock()
	Bench.finish(get_tree(), "snap_zone", _failures)


# 4. Key and lock: only a snap point in the lock's group is snapped (it was never found before
# the patch, so every body was refused).
func _test_key_and_lock() -> void:
	var lock := GXDKSnapZone.new()
	lock.detection_mask = GXDKPhysicsLayers.PICKABLE
	lock.radius = 0.08
	lock.require_snap_point_group = "key_red"
	add_child(lock)
	var place := Vector3(-0.6, 1.0, -0.4)
	lock.global_position = place
	var wrong := _make_box(place + Vector3(0, 0.03, 0))
	wrong.freeze = true
	await _frames(10)
	var wrong_snapped := GXDKSnapZone.captured_by(wrong) == lock
	wrong.queue_free()
	await _frames(5)
	var key := _make_box(place + Vector3(0, 0.03, 0))
	key.freeze = true
	for child in key.get_children():
		if child is GXDKSnapPoint:
			child.add_to_group("key_red")
	await _frames(10)
	var key_snapped := GXDKSnapZone.captured_by(key) == lock
	var key_place := key.global_position.distance_to(place + Vector3(0, 0.05, 0))
	print("key and lock: a box without the group snapped %s; the key snapped %s, %.3f m from its "
		% [wrong_snapped, key_snapped, key_place] + "place")
	if wrong_snapped or not key_snapped or key_place > 0.01:
		_failures.append("key and lock: wrong box %s, key %s at %.3f m" % [wrong_snapped,
			key_snapped, key_place])


# 1. Captured at the start, by its snap point (5 cm under the box's centre).
func _test_initial() -> void:
	var expected := ZONE + Vector3(0, 0.05, 0)
	var distance := _box.global_position.distance_to(expected)
	print("initial: captured %s, box %.3f m from its place, frozen %s" % [
		GXDKSnapZone.captured_by(_box) == _zone, distance, _box.freeze])
	if GXDKSnapZone.captured_by(_box) != _zone or distance > 0.01:
		_failures.append("initial: captured %s, %.3f m from its place" % [
			GXDKSnapZone.captured_by(_box) == _zone, distance])


# 2. Taken out by hand: no magnet and no preview during the delay.
func _test_delay_by_hand() -> void:
	var pose := _grab_pose()
	_input[0] = Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.2))
	await _frames(20)
	for i in 20:
		_input[0] = Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.2 * (1.0 - (i + 1) / 20.0)))
		await _frames(1)
	await _frames(5)
	_input[1] = 1.0
	await _frames(10)
	var held := [_pickup.get_picked_up() == _box, GXDKSnapZone.captured_by(_box) == null,
		_zone.get_recapture_wait(_box) > 0.0]
	# Hold it 2 cm off its place, in range, during half the delay.
	_input[0] = Transform3D(pose.basis, pose.origin + Vector3(0, 0.02, 0))
	var pulled := false
	var preview := false
	for i in 25:
		await _frames(1)
		pulled = pulled or GXDKSnapZone.closest_to(_box) == _zone
		preview = preview or _zone.get_preview() != null
	print("delay by hand: held [held, released, waiting] %s; during the delay pulled %s, preview %s"
		% [held, pulled, preview])
	if held != [true, true, true]:
		_failures.append("delay by hand: grabbing gives [held, released, waiting] %s" % [held])
	if pulled or preview:
		_failures.append("delay by hand: during the delay pulled %s, preview %s" % [pulled,
			preview])


# 3. The preview while held in range.
func _test_preview() -> void:
	var pose := _grab_pose_at(ZONE + Vector3(0, 0.05, 0))
	_input[0] = Transform3D(pose.basis, pose.origin + Vector3(0, 0.3, 0))
	await _frames(int(DELAY * 60) + 10)
	var away := _zone.get_preview()
	_input[0] = Transform3D(pose.basis, pose.origin + Vector3(0, 0.02, 0))
	await _frames(30)
	var ghost := _zone.get_preview()
	var shown := [ghost != null, GXDKSnapZone.closest_to(_box) == _zone]
	var meshes := ghost.get_child_count() if ghost else 0
	var offset := ghost.global_position.distance_to(ZONE + Vector3(0, 0.05, 0)) if ghost else -1.0
	_input[0] = Transform3D(pose.basis, pose.origin + Vector3(0, 0.4, 0))
	await _frames(20)
	var hidden := _zone.get_preview() == null
	_input[0] = Transform3D(pose.basis, pose.origin + Vector3(0, 0.02, 0))
	await _frames(30)
	_input[1] = 0.0
	await _frames(20)
	var snapped := [GXDKSnapZone.captured_by(_box) == _zone, _zone.get_preview() == null]
	print("preview: away %s; in range [shown, pulled] %s with %d meshes, %.3f m from the snap "
		% [away, shown, meshes, offset] + "place; moved away hidden %s; released [snapped, hidden] %s"
		% [hidden, snapped])
	if away:
		_failures.append("preview: shown with the box 30 cm away")
	if shown != [true, true] or meshes != 1 or offset > 0.01:
		_failures.append("preview: in range [shown, pulled] %s, %d meshes, %.3f m off" % [shown,
			meshes, offset])
	if not hidden:
		_failures.append("preview: still shown with the box 40 cm away")
	if snapped != [true, true]:
		_failures.append("preview: released in range [snapped, hidden] %s" % [snapped])
	_input[0] = _forward_pose(IDLE)
	await _frames(20)


# 2b. Released by code: not snapped again until the delay ends.
func _test_delay_by_code() -> void:
	_zone.release_captured_body()
	# As if something held it there.
	_box.freeze = true
	await _frames(10)
	var early := GXDKSnapZone.captured_by(_box) == _zone
	await _frames(int(DELAY * 60))
	var late := GXDKSnapZone.captured_by(_box) == _zone
	print("delay by code: snapped after 10 frames %s, after the delay %s" % [early, late])
	if early or not late:
		_failures.append("delay by code: snapped after 10 frames %s, after the delay %s" % [early,
			late])


func _make_box(center: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.collision_layer = GXDKPhysicsLayers.PICKABLE
	body.collision_mask = 3
	body.mass = 0.4
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = BOX
	cs.shape = shape
	body.add_child(cs)
	body.add_child(Bench.box_mesh(BOX, Color(0.3, 0.5, 0.8)))
	var point := GXDKGrabPoint.new()
	point.left_hand = false
	var x := Vector3.BACK
	var y := Vector3.UP
	point.transform = Transform3D(Basis(x, y, x.cross(y)), Vector3(0, 0, BOX.z * 0.5 + 0.045))
	body.add_child(point)
	var snap := GXDKSnapPoint.new()
	snap.position = Vector3(0, -BOX.y * 0.5, 0)
	body.add_child(snap)
	add_child(body)
	body.global_position = center
	return body


# The controller pose on the box's grab point, wherever the box is.
func _grab_pose() -> Transform3D:
	return _grab_pose_at(_box.global_position)


func _grab_pose_at(center: Vector3) -> Transform3D:
	var x := Vector3.BACK
	var y := Vector3.UP
	return Transform3D(Basis(x, y, x.cross(y)), center + Vector3(0, 0, BOX.z * 0.5 + 0.045))


func _forward_pose(at: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(Vector3.FORWARD, Vector3.UP), at)


func _frames(frames: int) -> void:
	for i in frames:
		_apply_input()
		await get_tree().physics_frame


func _apply_input() -> void:
	Bench.set_grip_pose(_tracker, _origin, _input[0])
	_tracker.set_input(&"grip", _input[1])
	_tracker.set_input(&"grip_click", _input[1] > 0.5)
