#-------------------------------------------------------------------------------
# test_cues.gd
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

## Headless test of [GXDKCues] (fork issue #19) with the GXDK hands and fake controllers:[br]
## 1. On a grabbable box: grabbing, the trigger of a [GXDKHeldAction] and releasing give
## [constant GXDKCues.GRABBED], [constant GXDKCues.HELD_ACTION] and [constant GXDKCues.RELEASED]
## once each with the right [GXDKPickup], the grab sound is played and the held highlight is on
## the box's mesh only while it is held.[br]
## 2. A [GXDKPointer] on the left hand that points at the box gives [constant GXDKCues.POINTED]
## once and the pointed highlight while it points.[br]
## 3. A [GXDKSnapZone] that captures and releases the box: [constant GXDKCues.SNAPPED] and
## [constant GXDKCues.UNSNAPPED] on the zone's cues and on the box's; the zone's cues forget a
## body that is gone.[br]
## 5. A zone with an [member GXDKSnapZone.initial_body] plays no [constant GXDKCues.SNAPPED] when
## the scene loads, neither on its cues nor on the body's; releasing it gives
## [constant GXDKCues.UNSNAPPED].[br]
## 4. A drawer ([GXDKHandleJoint] slider of 0.35 m) with cues on its handle and
## [member GXDKCues.detent_step] 0.05: opening it gives 7 [constant GXDKCues.DETENT] and one
## [constant GXDKCues.LIMIT].
## Usage: [code]res://tests/test_cues.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")

## Centre of the table's top face.
const TABLE := Vector3(0.2, 0.75, -0.45)
const BOX := Vector3(0.1, 0.12, 0.1)
const IDLE := [Vector3(-0.25, 1.0, -0.1), Vector3(0.25, 1.0, -0.1)]

var _trackers: Array[XRControllerTracker] = []
var _origin: Node3D
var _pickups: Array[GXDKPickup] = []
var _pointer: GXDKPointer
var _failures: Array[String] = []
# Per side: [pose, grip, trigger].
var _input := [[Transform3D(), 0.0, 0.0], [Transform3D(), 0.0, 0.0]]
# Per GXDKCues: [[event, by], ...]
var _cues: Dictionary = {}


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.35, 0.35, 0.38))
	Bench.add_box(self, TABLE - Vector3(0, 0.375, 0), Vector3(0.8, 0.75, 0.5),
		Color(0.55, 0.42, 0.3))
	Bench.desktop_camera(self)
	var player := Bench.make_player(0)
	for side in 2:
		var hand := player.get_node("XROrigin3D/%sCollisionHand" % ["Left", "Right"][side])
		var pickup := GXDKPickup.new()
		pickup.name = "GXDKPickup"
		pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK
		hand.add_child(pickup)
		_pickups.append(pickup)
	_pickups[1].add_child(GXDKHeldAction.new())
	_pointer = GXDKPointer.new()
	_pointer.collide_with_bodies = true
	_pointer.collision_mask = 2
	_pointer.enabled = false
	player.get_node("XROrigin3D/LeftCollisionHand").add_child(_pointer)
	add_child(player)
	_origin = player.get_node("XROrigin3D")
	for side in 2:
		_trackers.append(Bench.add_controller_tracker(side))
		_input[side][0] = Transform3D(Basis(), IDLE[side])
	await _frames(30)
	var box := _make_box()
	var cues := _add_cues(box)
	# The zone is there from the start (far away), so it sees which hand held the box.
	var zone := GXDKSnapZone.new()
	zone.position = Vector3(-0.8, 1.0, -0.6)
	add_child(zone)
	var zone_cues := _add_cues(zone)
	cues.grabbed_sound = AudioStreamWAV.new()
	cues.held_highlight = StandardMaterial3D.new()
	cues.pointed_highlight = StandardMaterial3D.new()
	await _frames(10)
	await _test_grab(box, cues)
	await _test_pointer(box, cues)
	await _test_snap(box, cues, zone, zone_cues)
	await _test_initial_body()
	await _test_detents()
	Bench.finish(get_tree(), "cues", _failures)


# 1. Grab, trigger and release.
func _test_grab(box: RigidBody3D, cues: GXDKCues) -> void:
	var mesh := box.find_children("*", "MeshInstance3D", false, false)[0] as MeshInstance3D
	await _grab(1, box)
	if _pickups[1].get_picked_up() != box:
		_failures.append("grab: the right hand does not grab the box")
		return
	if mesh.material_overlay != cues.held_highlight:
		_failures.append("grab: the box does not carry the held highlight")
	if cues._player.stream != cues.grabbed_sound:
		_failures.append("grab: the grab sound is not played")
	_input[1][2] = 1.0
	await _frames(5)
	_input[1][2] = 0.0
	await _frames(5)
	await _drop(1)
	if mesh.material_overlay != null:
		_failures.append("grab: the highlight stays after releasing")
	_expect(cues, [[GXDKCues.Event.GRABBED, _pickups[1]], [GXDKCues.Event.HELD_ACTION, _pickups[1]],
		[GXDKCues.Event.RELEASED, _pickups[1]]], "grab, trigger and release")


# 2. The left hand's pointer at the box.
func _test_pointer(box: RigidBody3D, cues: GXDKCues) -> void:
	var mesh := box.find_children("*", "MeshInstance3D", false, false)[0] as MeshInstance3D
	_pointer.enabled = true
	# The pointer's -Z: it is turned until its ray goes through the box.
	var target := box.global_position + Vector3(0, BOX.y * 0.5, 0)
	var hand_pos: Vector3 = target + Vector3(-0.3, 0.15, 0.35)
	var pose := Transform3D(Basis(), hand_pos)
	_input[0][0] = pose
	await _frames(10)
	var aim := _pointer.global_transform
	var correction := Basis.looking_at(target - aim.origin) * aim.basis.inverse()
	_input[0][0] = Transform3D(correction * pose.basis, hand_pos)
	await _frames(20)
	var on: bool = _pointer._focus_on == box
	print("pointer: focus on %s" % [_pointer._focus_on.name if _pointer._focus_on else "nothing"])
	if not on:
		_failures.append("pointer: the pointer does not reach the box")
	elif mesh.material_overlay != cues.pointed_highlight:
		_failures.append("pointer: the box does not carry the pointed highlight")
	_input[0][0] = Transform3D(Basis(), IDLE[0])
	await _frames(15)
	_pointer.enabled = false
	if on and mesh.material_overlay != null:
		_failures.append("pointer: the highlight stays after pointing away")
	_expect(cues, [[GXDKCues.Event.POINTED, _pointer]] if on else [], "pointer")


# 3. A snap zone that captures and releases the box.
func _test_snap(box: RigidBody3D, cues: GXDKCues, zone: GXDKSnapZone,
		zone_cues: GXDKCues) -> void:
	zone.capture_node(box)
	await _frames(5)
	# Disabled on release: otherwise it captures the box again, which is still in its range.
	zone.enabled = false
	zone.release_captured_body()
	await _frames(5)
	_expect(zone_cues, [[GXDKCues.Event.SNAPPED, _pickups[1]],
		[GXDKCues.Event.UNSNAPPED, _pickups[1]]], "zone")
	_expect(cues, [[GXDKCues.Event.SNAPPED, _pickups[1]],
		[GXDKCues.Event.UNSNAPPED, _pickups[1]]], "box in a zone")
	# The zone's cues forget a body that is gone.
	var gone := RigidBody3D.new()
	zone_cues._holders[gone] = _pickups[0]
	gone.free()
	await _frames(2)
	if not zone_cues._holders.is_empty():
		_failures.append("zone: its cues keep %d bodies that are gone or snapped"
				% zone_cues._holders.size())
	zone.queue_free()


# 5. A zone that holds a body from the start (initial_body) plays no SNAPPED, neither on its cues
# nor on the body's; taking it out still gives UNSNAPPED.
func _test_initial_body() -> void:
	var box := _make_box()
	var cues := _add_cues(box)
	var zone := GXDKSnapZone.new()
	zone.position = TABLE + Vector3(0, 0.3, 0)
	zone.initial_body = box
	var zone_cues := GXDKCues.new()
	zone.add_child(zone_cues)
	_listen(zone_cues)
	add_child(zone)
	await _frames(10)
	if zone.get_captured_node() != box or not zone.is_initial_capture():
		_failures.append("initial body: the zone does not hold it as its initial capture")
	_expect(zone_cues, [], "zone with an initial body")
	_expect(cues, [], "initial body")
	zone.enabled = false
	zone.release_captured_body()
	await _frames(5)
	if zone.is_initial_capture():
		_failures.append("initial body: still an initial capture after the release")
	_expect(zone_cues, [[GXDKCues.Event.UNSNAPPED, null]], "zone releases its initial body")
	_expect(cues, [[GXDKCues.Event.UNSNAPPED, null]], "initial body released")
	zone.queue_free()
	box.queue_free()


# 4. Detents and limit of a drawer.
func _test_detents() -> void:
	var joint := GXDKHandleJoint.new()
	joint.motion = GXDKHandleJoint.Motion.SLIDER
	joint.axis = Vector3.BACK
	joint.max_value = 0.35
	joint.position = Vector3(-0.6, 0.8, -0.5)
	add_child(joint)
	var handle := GXDKHandle.new()
	var cs := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.04
	cs.shape = shape
	handle.add_child(cs)
	joint.add_child(handle)
	var cues := GXDKCues.new()
	cues.detent_step = 0.05
	handle.add_child(cues)
	_listen(cues)
	await _frames(5)
	joint.move_to(0.35, 0.5)
	await _frames(60)
	var detents := (_cues[cues] as Array).filter(func(c: Array) -> bool:
		return c[0] == GXDKCues.Event.DETENT).size()
	var limits := (_cues[cues] as Array).filter(func(c: Array) -> bool:
		return c[0] == GXDKCues.Event.LIMIT).size()
	print("drawer: %d detents, %d limits (value %.3f)" % [detents, limits, joint.value])
	if detents != 7 or limits != 1:
		_failures.append("drawer: %d detents and %d limits (expected 7 and 1)" % [detents, limits])


func _add_cues(target: Node) -> GXDKCues:
	var cues := GXDKCues.new()
	target.add_child(cues)
	_listen(cues)
	return cues


func _listen(cues: GXDKCues) -> void:
	_cues[cues] = []
	cues.cue_played.connect(func(event: GXDKCues.Event, by: Node) -> void:
		(_cues[cues] as Array).append([event, by]))


func _expect(cues: GXDKCues, expected: Array, label: String) -> void:
	var got: Array = _cues[cues]
	print("%s: %s" % [label, _describe(got)])
	if got != expected:
		_failures.append("%s: cues %s, expected %s" % [label, _describe(got), _describe(expected)])
	got.clear()


func _describe(cues: Array) -> String:
	var out: Array[String] = []
	for c: Array in cues:
		var by := "-"
		if c[1] == _pickups[0]:
			by = "L"
		elif c[1] == _pickups[1]:
			by = "R"
		elif c[1] == _pointer:
			by = "pointer"
		out.append("%s %s" % [GXDKCues.Event.keys()[c[0]], by])
	return "[%s]" % ", ".join(out)


func _make_box() -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = "Box"
	body.collision_layer = 3
	body.collision_mask = 3
	body.mass = 0.4
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = BOX
	cs.shape = shape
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
	add_child(body)
	body.global_position = TABLE
	return body


# Takes hand [param side] in front of [param box] (palm towards it), presses the grip and lifts
# it 5 cm.
func _grab(side: int, box: Node3D) -> void:
	var center := box.global_position + Vector3(0, BOX.y * 0.5, 0)
	var pose := Transform3D(_palm_toward(Vector3.FORWARD, Vector3.UP),
		center + Vector3(0, 0, BOX.z * 0.5 + 0.045))
	var far := Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.15))
	_input[side][0] = far
	await _frames(20)
	for i in 20:
		_input[side][0] = far.interpolate_with(pose, (i + 1) / 20.0)
		await _frames(1)
	await _frames(10)
	_input[side][1] = 1.0
	await _frames(25)
	_input[side][0] = Transform3D(pose.basis, pose.origin + Vector3(0, 0.05, 0))
	await _frames(15)


func _drop(side: int) -> void:
	_input[side][1] = 0.0
	await _frames(5)
	var pose: Transform3D = _input[side][0]
	_input[side][0] = Transform3D(pose.basis, pose.origin + Vector3(0, 0.1, 0.25))
	await _frames(40)


# Right hand palm (its -X) towards [param dir].
func _palm_toward(dir: Vector3, up: Vector3) -> Basis:
	var x := -dir.normalized()
	var y := (up - x * x.dot(up)).normalized()
	return Basis(x, y, x.cross(y))


func _frames(frames: int) -> void:
	for i in frames:
		for side in 2:
			Bench.set_grip_pose(_trackers[side], _origin, _input[side][0])
			_trackers[side].set_input(&"grip", _input[side][1])
			_trackers[side].set_input(&"grip_click", _input[side][1] > 0.5)
			_trackers[side].set_input(&"trigger", _input[side][2])
			_trackers[side].set_input(&"trigger_click", _input[side][2] > 0.5)
		await get_tree().physics_frame
