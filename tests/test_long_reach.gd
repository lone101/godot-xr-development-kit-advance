#-------------------------------------------------------------------------------
# test_long_reach.gd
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

## Headless test of [GXDKLongReach] and [GXDKReachable] (fork issue #21) with the GXDK right
## hand, a fake controller and a [GXDKPickup], a [GXDKPointer], a [GXDKLongReach] and a
## [GXDKHandFocus] on that hand:[br]
## 1. A box without [GXDKReachable] on the ray is no candidate; one with it is (highlighted, the
## focus is [constant GXDKHandFocus.Function.LONG_REACH] and the pointer is off); a box beyond
## [member GXDKReachable.max_distance] is not; a UI panel in front of it hides it; with the ray
## 3 cm to the side, the aim help still finds it.[br]
## 2. [constant GXDKReachable.Mode.PULL]: the grip makes it fly to the hand with the collision
## exceptions of a grab (the pickup stays on), and the [GXDKPickup] ends up holding it by its
## [GXDKGrabPoint]; the highlight goes away; releasing the grip drops it.[br]
## 3. [constant GXDKReachable.Mode.HOLD_AT_RANGE]: the box stays at its distance and follows the
## hand up, [member GXDKLongReach.range_action] pushes it away, and releasing the grip lets it go
## without the pickup holding it.
## Usage: [code]res://tests/test_long_reach.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")

const BOX := Vector3(0.1, 0.1, 0.1)
const HAND := Vector3(0.25, 1.2, -0.1)
const F := GXDKHandFocus.Function

var _tracker: XRControllerTracker
var _origin: Node3D
var _hand: GXDKCollisionHand
var _pickup: GXDKPickup
var _pointer: GXDKPointer
var _reach: GXDKLongReach
var _focus: GXDKHandFocus
var _panel: GXDKUI2Din3D
var _failures: Array[String] = []
var _events: Array[String] = []
var _candidates: Array[String] = []
# [pose, grip, stick].
var _input := [Transform3D(Basis.looking_at(Vector3.FORWARD, Vector3.UP), HAND), 0.0,
	Vector2.ZERO]


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(12, 0.1, 12), Color(0.35, 0.35, 0.38))
	Bench.desktop_camera(self)
	var player := Bench.make_player(0)
	_hand = player.get_node("XROrigin3D/RightCollisionHand")
	_pickup = GXDKPickup.new()
	_pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK
	_hand.add_child(_pickup)
	_pointer = GXDKPointer.new()
	_hand.add_child(_pointer)
	_reach = GXDKLongReach.new()
	_hand.add_child(_reach)
	_focus = GXDKHandFocus.new()
	_hand.add_child(_focus)
	add_child(player)
	_origin = player.get_node("XROrigin3D")
	_reach.candidate_changed.connect(func(body: PhysicsBody3D) -> void:
		_candidates.append(String(body.name) if body else "none"))
	_reach.reach_started.connect(func(body: PhysicsBody3D, mode: int) -> void:
		_events.append("started %s %s" % [body.name, GXDKReachable.Mode.keys()[mode]]))
	_reach.reach_ended.connect(func(body: PhysicsBody3D, grabbed: bool) -> void:
		_events.append("ended %s %s" % [body.name, grabbed]))
	_tracker = XRControllerTracker.new()
	_tracker.name = &"right_hand"
	_tracker.hand = XRPositionalTracker.TRACKER_HAND_RIGHT
	_apply_input()
	XRServer.add_tracker(_tracker)
	_make_panel()
	await _frames(40)
	await _test_candidates()
	await _test_pull()
	await _test_hold_at_range()
	Bench.finish(get_tree(), "long_reach", _failures)


# 1. What the ray takes as candidate.
func _test_candidates() -> void:
	var plain := _make_box("Plain", _on_ray(2.0), -1)
	await _frames(10)
	var plain_candidate := _reach.get_candidate()
	plain.queue_free()
	var box := _make_box("Pull", _on_ray(2.0), GXDKReachable.Mode.PULL)
	var mesh := box.get_node("Mesh") as MeshInstance3D
	_candidates.clear()
	await _frames(10)
	var signals := _candidates.duplicate()
	var on_ray := [_reach.get_candidate() == box, mesh.material_overlay != null,
		_focus.get_focus(), _pointer.enabled]
	GXDKReachable.get_reachable(box).max_distance = 1.5
	await _frames(5)
	var too_far := _reach.get_candidate()
	GXDKReachable.get_reachable(box).max_distance = 0.0
	_panel.global_transform = Transform3D(Basis.looking_at(_ray_direction(), Vector3.UP),
		_on_ray(1.0))
	await _frames(5)
	var behind_panel := _reach.get_candidate()
	_panel.global_position = Vector3(0, -10, 0)
	# The ray 3 cm to the side of the box's face.
	var side := _ray_direction().cross(Vector3.UP).normalized()
	box.global_position += side * (BOX.x * 0.5 + 0.03)
	await _frames(5)
	var aim_help := _reach.get_candidate() == box
	box.global_position -= side * (BOX.x * 0.5 + 0.03)
	await _frames(5)
	print("candidates: plain %s; reachable [candidate, highlighted, focus, pointer] %s; "
		% [plain_candidate, on_ray] + "too far %s; behind a panel %s; aim help %s"
		% [too_far, behind_panel, aim_help])
	if plain_candidate:
		_failures.append("candidates: a box without GXDKReachable is a candidate")
	if signals != ["Pull"]:
		_failures.append("candidates: candidate_changed gives %s" % [signals])
	if on_ray != [true, true, F.LONG_REACH, false]:
		_failures.append("candidates: on the ray gives candidate %s, highlight %s, focus %s, "
			% [on_ray[0], on_ray[1], _name(on_ray[2])] + "pointer %s" % on_ray[3])
	if too_far:
		_failures.append("candidates: a box beyond its max_distance is a candidate")
	if behind_panel:
		_failures.append("candidates: a box behind a UI panel is a candidate")
	if not aim_help:
		_failures.append("candidates: the aim help does not find the box 3 cm to the side")
	box.queue_free()
	await _frames(5)


# 2. Pulling a box to the hand.
func _test_pull() -> void:
	var box := _make_box("Pull", _on_ray(2.0), GXDKReachable.Mode.PULL)
	var mesh := box.get_node("Mesh") as MeshInstance3D
	var player := _hand.get_collision_parent()
	await _frames(10)
	_events.clear()
	_input[1] = 1.0
	await _frames(6)
	var flying := [_reach.is_reaching(), player.get_collision_exceptions().has(box),
		_hand.get_collision_exceptions().has(box), _focus.get_focus(), _pickup.enabled,
		_pointer.enabled]
	var frames := 0
	while not _pickup.has_picked_up() and frames < 120:
		await _frames(1)
		frames += 1
	await _frames(30)
	var held := [_pickup.get_picked_up() == box, _pickup.get_picked_up_grab_point() != null,
		_focus.get_focus(), mesh.material_overlay == null, _reach.is_reaching()]
	var distance := box.global_position.distance_to(_pickup.global_position)
	var events := _events.duplicate()
	_input[1] = 0.0
	await _frames(10)
	var dropped := _pickup.has_picked_up()
	print("pull: flying [reaching, player exception, hand exception, focus, pickup, pointer] %s; "
		% [flying] + "held after %d frames [held, grab point, focus, no highlight, reaching] %s "
		% [frames, held] + "at %.2f m; events %s; dropped %s" % [distance, events, not dropped])
	if flying != [true, true, true, F.LONG_REACH, true, false]:
		_failures.append("pull: during the flight %s" % [flying])
	if held != [true, true, F.GRAB, true, false] or distance > 0.3:
		_failures.append("pull: after %d frames held %s at %.2f m" % [frames, held, distance])
	if events != ["started Pull PULL", "ended Pull true"]:
		_failures.append("pull: events %s" % [events])
	if dropped:
		_failures.append("pull: releasing the grip does not drop the box")
	box.queue_free()
	await _frames(20)


# 3. Holding a box at range.
func _test_hold_at_range() -> void:
	var box := _make_box("Hold", _on_ray(2.0), GXDKReachable.Mode.HOLD_AT_RANGE)
	await _frames(20)
	var start := box.global_position
	var start_distance := start.distance_to(_reach.global_position)
	_events.clear()
	_input[1] = 1.0
	await _frames(10)
	var pose: Transform3D = _input[0]
	for i in 20:
		_input[0] = Transform3D(pose.basis, pose.origin + Vector3(0, 0.2 * (i + 1) / 20.0, 0))
		await _frames(1)
	await _frames(40)
	var rise := box.global_position.y - start.y
	var distance := box.global_position.distance_to(_reach.global_position)
	var holding := [_reach.get_reached() == box, _pickup.has_picked_up(), _focus.get_focus()]
	_reach.range_action = "primary"
	_input[2] = Vector2(0, 1)
	await _frames(30)
	_input[2] = Vector2.ZERO
	await _frames(20)
	var pushed := box.global_position.distance_to(_reach.global_position)
	_input[1] = 0.0
	await _frames(10)
	var after := [_reach.is_reaching(), _pickup.has_picked_up()]
	var events := _events.duplicate()
	print("hold: rose %.2f m, distance %.2f -> %.2f m, [reached, pickup holds, focus] %s; "
		% [rise, start_distance, distance, holding] + "pushed to %.2f m; released "
		% pushed + "[reaching, pickup holds] %s; events %s" % [after, events])
	if absf(rise - 0.2) > 0.08 or absf(distance - start_distance) > 0.15:
		_failures.append("hold: the box rose %.2f m (0.2) and is at %.2f m (%.2f)" % [rise,
			distance, start_distance])
	if holding != [true, false, F.LONG_REACH]:
		_failures.append("hold: while held %s" % [holding])
	if pushed - distance < 0.5:
		_failures.append("hold: range_action moved it from %.2f to %.2f m" % [distance, pushed])
	if after != [false, false] or events != ["started Hold HOLD_AT_RANGE", "ended Hold false"]:
		_failures.append("hold: after the release %s, events %s" % [after, events])
	_input[0] = pose
	box.queue_free()
	await _frames(5)


func _ray_direction() -> Vector3:
	return -_reach.global_basis.z.normalized()


func _on_ray(distance: float) -> Vector3:
	return _reach.global_position + _ray_direction() * distance


# A box centred at [param center] on a pedestal; with a [GXDKReachable] of [param mode] (-1: none)
# and a grab point for the right hand.
func _make_box(box_name: String, center: Vector3, mode: int) -> RigidBody3D:
	var pedestal_height := center.y - BOX.y * 0.5
	Bench.add_box(self, Vector3(center.x, pedestal_height * 0.5, center.z),
		Vector3(0.15, pedestal_height, 0.15), Color(0.5, 0.45, 0.4))
	var body := RigidBody3D.new()
	body.name = box_name
	body.collision_layer = GXDKPhysicsLayers.PICKABLE
	body.collision_mask = 3
	body.mass = 0.4
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = BOX
	cs.shape = shape
	body.add_child(cs)
	var mesh := Bench.box_mesh(BOX, Color(0.3, 0.5, 0.8))
	mesh.name = "Mesh"
	body.add_child(mesh)
	var point := GXDKGrabPoint.new()
	point.left_hand = false
	var x := Vector3.BACK
	var y := Vector3.UP
	point.transform = Transform3D(Basis(x, y, x.cross(y)), Vector3(0, 0, BOX.z * 0.5 + 0.045))
	body.add_child(point)
	if mode >= 0:
		var reachable := GXDKReachable.new()
		reachable.mode = mode
		body.add_child(reachable)
	add_child(body)
	body.global_position = center
	return body


func _make_panel() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(200, 200)
	add_child(viewport)
	var button := Button.new()
	button.set_anchors_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(button)
	_panel = GXDKUI2Din3D.new()
	_panel.display_viewport = viewport
	_panel.display_size = Vector2(0.5, 0.5)
	add_child(_panel)
	_panel.global_position = Vector3(0, -10, 0)


func _name(function: int) -> String:
	return GXDKHandFocus.Function.keys()[function]


func _frames(frames: int) -> void:
	for i in frames:
		_apply_input()
		await get_tree().physics_frame


func _apply_input() -> void:
	Bench.set_grip_pose(_tracker, _origin, _input[0])
	_tracker.set_input(&"grip", _input[1])
	_tracker.set_input(&"grip_click", _input[1] > 0.5)
	_tracker.set_input(&"primary", _input[2])
