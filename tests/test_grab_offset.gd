#-------------------------------------------------------------------------------
# test_grab_offset.gd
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

## Headless test of where the hand sits on what it holds (fork issue #117, patch P66), with the GXDK
## hands and fake controllers. At the instant of the grab the physical hand ([GXDKCollisionHand])
## is a gap away from its controller, in two ways: [i]away[/i], the controller on the grab point
## and the physical hand moved off it (a fast hand), and [i]held back[/i], the physical hand on
## the point and the controller pushed past it into the object (a touch). It fails if, with the
## controller still and the hand free of contacts, the [GXDKPickup] ends more than
## [constant MAX_MM] mm or [constant MAX_DEG]° away from its [GXDKGrabPoint], or if the object
## moves more than [constant MAX_STEP_SHARE] of its whole way in one physics step (a jump):[br]
## - a floating [RigidBody3D] grabbed with the right hand and gaps of 0, 5, 15 and 30 mm, and
##   15 mm turned 10°, both ways;[br]
## - the same body then grabbed with the left hand too, 15 mm away: both hands on their
##   points;[br]
## - a [StaticBody3D] grabbed 15 mm away.[br]
## Before P66 the gap stayed between the hand and its point until the release, and the object
## jumped to the physical hand.[br]
## Usage: [code]res://tests/test_grab_offset.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
## Centre of the held box, floating.
const AT := Vector3(0.1, 1.2, -0.45)
const SIZE := Vector3(0.4, 0.1, 0.1)
## Grab points: 15 cm to each side of the centre, 4.5 cm in front of the front face.
const POINT_X := 0.15
const POINT_Z := 0.045
const IDLE := [Vector3(-0.25, 1.0, -0.1), Vector3(0.35, 1.0, -0.1)]
## Gaps of the physical hand from the controller when grabbing: [mm, degrees about its Y].
const GAPS := [[0.0, 0.0], [5.0, 0.0], [15.0, 0.0], [30.0, 0.0], [15.0, 10.0]]
const MAX_MM := 0.5
const MAX_DEG := 0.5
## Share of the whole correction the object may move in a single physics step.
const MAX_STEP_SHARE := 0.35
## Physics frames the grab has to settle.
const SETTLE_FRAMES := 60

var _trackers: Array[XRControllerTracker] = []
var _origin: Node3D
var _hands: Array[GXDKCollisionHand] = []
var _pickups: Array[GXDKPickup] = []
var _failures: Array[String] = []
# Per side: [pose, grip].
var _input := [[Transform3D(), 0.0], [Transform3D(), 0.0]]


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.35, 0.35, 0.38))
	Bench.desktop_camera(self)
	var player := Bench.make_player(0)
	for side in 2:
		var hand := player.get_node("XROrigin3D/%sCollisionHand" % ["Left", "Right"][side])
		var pickup := GXDKPickup.new()
		pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK
		hand.add_child(pickup)
		_hands.append(hand as GXDKCollisionHand)
		_pickups.append(pickup)
	add_child(player)
	_origin = player.get_node("XROrigin3D")
	for side in 2:
		_trackers.append(Bench.add_controller_tracker(side))
		_input[side][0] = Transform3D(Basis(), IDLE[side])
	await _frames(30)
	for gap: Array in GAPS:
		for held_back in [false, true]:
			await _test_one_hand(gap[0], gap[1], held_back)
	await _test_two_hands()
	await _test_static()
	Bench.finish(get_tree(), "grab_offset", _failures)


# The right hand grabs a floating box with its physical hand [param mm] mm and [param deg]° from
# the controller ([param held_back]: the controller inside, see the class description).
func _test_one_hand(mm: float, deg: float, held_back: bool) -> void:
	var label := "%.0f mm %.0f° %s" % [mm, deg, "held back" if held_back else "away"]
	await _place_hand(1)
	var box := await _make_body(RigidBody3D.new(), label)
	if not box:
		return
	var steps := await _grab_and_settle(1, box, mm, deg, held_back, label)
	if not steps.is_empty():
		_check_on_point(1, box, label)
	await _release(box)


# The right hand holds the box and the left one grabs it too, 15 mm away.
func _test_two_hands() -> void:
	var label := "two hands"
	await _place_hand(1)
	await _place_hand(0)
	var box := await _make_body(RigidBody3D.new(), label)
	if not box:
		return
	if (await _grab_and_settle(1, box, 0.0, 0.0, false, label + " (right)")).is_empty():
		await _release(box)
		return
	if not (await _grab_and_settle(0, box, 15.0, 0.0, false, label + " (left)")).is_empty():
		for side in 2:
			_check_on_point(side, box, "%s (%s)" % [label, ["left", "right"][side]])
	await _release(box)


# The right hand grabs a static body, 15 mm away.
func _test_static() -> void:
	var label := "static"
	await _place_hand(1)
	var body := await _make_body(StaticBody3D.new(), label)
	if not body:
		return
	if not (await _grab_and_settle(1, body, 15.0, 0.0, false, label)).is_empty():
		_check_on_point(1, body, label)
	await _release(body)


# Presses the grip of hand [param side] with its physical hand [param mm] mm and [param deg]° from
# the controller at the instant of the grab (away from the point, or [param held_back] on it with
# the controller inside), keeps the controller still and measures how the body moves meanwhile.
# Returns the largest step [mm, degrees], or nothing if it does not grab.
func _grab_and_settle(side: int, body: PhysicsBody3D, mm: float, deg: float, held_back: bool,
		label: String) -> Array:
	var before := body.global_transform
	_input[side][1] = 1.0
	_apply_input()
	# After the physics step and before GXDKPickup._process(), which grabs.
	await get_tree().process_frame
	var hand := _hands[side]
	# Away from the object: +X of the right hand's palm frame, -X of the left's; up and sideways.
	var away := Vector3(1.0 if side == 1 else -1.0, 1.0, 1.0).normalized()
	var on_point: Transform3D = _input[side][0]
	if held_back:
		_input[side][0] = on_point \
			* Transform3D(Basis(Vector3.UP, deg_to_rad(-deg)), -away * mm * 0.001)
		_apply_input()
		hand.global_transform = on_point
	else:
		hand.global_transform = on_point \
			* Transform3D(Basis(Vector3.UP, deg_to_rad(deg)), away * mm * 0.001)
	var gap := hand.get_tracked_transform().origin.distance_to(_pickups[side].global_position)
	var step_mm := 0.0
	var step_deg := 0.0
	var last := before
	for i in SETTLE_FRAMES:
		await _frames(1)
		if i == 0 and _pickups[side].get_picked_up() != body:
			_failures.append("%s: not grabbed" % label)
			return []
		var now := body.global_transform
		step_mm = maxf(step_mm, now.origin.distance_to(last.origin) * 1000.0)
		step_deg = maxf(step_deg, _angle(now.basis, last.basis))
		last = now
	var total_mm := last.origin.distance_to(before.origin) * 1000.0
	var total_deg := _angle(last.basis, before.basis)
	print("%-24s gap %4.1f mm | body moved %5.2f mm %5.2f° | largest step %5.2f mm %5.2f°"
		% [label + ":", gap * 1000.0, total_mm, total_deg, step_mm, step_deg])
	if step_mm > total_mm * MAX_STEP_SHARE + 0.3 or step_deg > total_deg * MAX_STEP_SHARE + 0.2:
		_failures.append("%s: the body jumps %.2f mm %.2f° in one step of %.2f mm %.2f°"
			% [label, step_mm, step_deg, total_mm, total_deg])
	return [step_mm, step_deg]


# Fails if the pickup of hand [param side] is not on its grab point of [param body].
func _check_on_point(side: int, body: PhysicsBody3D, label: String) -> void:
	var pickup := _pickups[side]
	var point := pickup.get_picked_up_grab_point()
	if not point or point.get_parent() != body:
		_failures.append("%s: not held by its grab point" % label)
		return
	var on := point.get_hand_transform(pickup.global_position)
	var mm := pickup.global_position.distance_to(on.origin) * 1000.0
	var deg := _angle(pickup.global_basis, on.basis)
	print("%-24s hand %5.2f mm %5.2f° from its point" % [label + ":", mm, deg])
	if mm > MAX_MM or deg > MAX_DEG:
		_failures.append("%s: the hand is %.2f mm %.2f° from its point" % [label, mm, deg])


# Opens both hands, takes them back and frees [param body].
func _release(body: Node) -> void:
	for side in 2:
		_input[side][1] = 0.0
	await _frames(10)
	for side in 2:
		_input[side][0] = Transform3D(Basis(), IDLE[side])
	await _frames(20)
	body.queue_free()
	await _frames(5)


# Takes controller [param side] to its grab point of the box at [constant AT] (it is not there yet).
func _place_hand(side: int) -> void:
	var from: Transform3D = _input[side][0]
	var to := _point_pose(side)
	for i in 20:
		_input[side][0] = from.interpolate_with(to, (i + 1) / 20.0)
		await _frames(1)
	await _frames(15)


# Pose of grab point [param side] of the box at [constant AT].
func _point_pose(side: int) -> Transform3D:
	return Transform3D(Bench.palm_toward(Vector3.FORWARD, Vector3.UP, side),
		AT + Vector3(POINT_X * (1.0 if side == 1 else -1.0), 0.0, SIZE.z * 0.5 + POINT_Z))


# [param body] as a box of [constant SIZE] at [constant AT], without gravity, with a grab point
# per hand. Returns null (and fails) if the hands waiting on its points push it.
func _make_body(body: PhysicsBody3D, label: String) -> PhysicsBody3D:
	body.name = "Box"
	body.collision_layer = GXDKPhysicsLayers.PICKABLE
	body.collision_mask = 3
	if body is RigidBody3D:
		(body as RigidBody3D).gravity_scale = 0.0
		(body as RigidBody3D).mass = 0.4
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = SIZE
	cs.shape = shape
	body.add_child(cs)
	body.add_child(Bench.box_mesh(SIZE, Color(0.3, 0.5, 0.8)))
	for side in 2:
		var point := GXDKGrabPoint.new()
		point.name = "Point%d" % side
		point.left_hand = side == 0
		point.right_hand = side == 1
		point.transform = Transform3D(Basis(), -AT) * _point_pose(side)
		body.add_child(point)
	add_child(body)
	body.global_position = AT
	await _frames(10)
	var moved := body.global_position.distance_to(AT) * 1000.0
	if moved > 0.1:
		_failures.append("%s: the waiting hands push the box %.2f mm" % [label, moved])
		body.queue_free()
		await _frames(5)
		return null
	return body


func _angle(a: Basis, b: Basis) -> float:
	return rad_to_deg((a.orthonormalized() * b.orthonormalized().inverse())
		.get_rotation_quaternion().get_angle())


func _apply_input() -> void:
	for side in 2:
		Bench.set_grip_pose(_trackers[side], _origin, _input[side][0])
		_trackers[side].set_input(&"grip", _input[side][1])
		_trackers[side].set_input(&"grip_click", _input[side][1] > 0.5)


func _frames(n: int) -> void:
	await Bench.physics_frames(get_tree(), n, _apply_input)
