#-------------------------------------------------------------------------------
# test_world_pull.gd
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

## Headless test of [GXDKWorldPullMovement] with the GXDK player
## ([code]prefabs/gxdk_character_body_3d.tscn[/code]) and the [GXDKDesktopSimulator]. It checks
## that holding the grip in the air with one hand and pulling it back moves the player forwards
## (and takes control of the handler), that letting go stops it dead and gives the control back,
## that pulling down lifts the player and it falls again on letting go, that with
## [member GXDKWorldPullMovement.move_vertically] off it does not rise, that two hands turning
## around each other turn the player, that spreading them with
## [member GXDKWorldPullMovement.two_hand_scale] lowers the world scale within its limits, and that
## a hand that grabs a handhold climbs instead of pulling, and that a grip press while the hand's
## [GXDKLongReach] has a candidate reaches it without pulling (and pulls once the reach lets go).
## Usage: [code]res://tests/test_world_pull.tscn[/code].

const Bench := preload("res://tests/gxdk_test_bench.gd")
const PLAYER_SCENE := "res://addons/gxdk_advance/prefabs/gxdk_character_body_3d.tscn"
const LEFT := GXDKDesktopSimulator.LEFT
const RIGHT := GXDKDesktopSimulator.RIGHT
const TOLERANCE := 0.08

var _sim: GXDKDesktopSimulator
var _player: CharacterBody3D
var _handler: GXDKLocomotionHandler
var _pull: GXDKWorldPullMovement
var _pickup: GXDKPickup
var _origin: XROrigin3D
var _events: Array = []
var _rest_y := NAN
var _failures: Array[String] = []


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(40, 0.1, 40), Color(0.35, 0.35, 0.38))
	_sim = GXDKDesktopSimulator.new()
	add_child(_sim)
	if not _sim.is_active():
		_failures.append("the simulator does not activate without XR")
		Bench.finish(get_tree(), "world_pull", _failures)
		return
	_player = (load(PLAYER_SCENE) as PackedScene).instantiate() as CharacterBody3D
	_pull = GXDKWorldPullMovement.new()
	_pull.name = "GXDKWorldPullMovement"
	_pull.pull_started.connect(func(n: int) -> void: _events.append("started %d" % n))
	_pull.pull_ended.connect(func() -> void: _events.append("ended"))
	_player.add_child(_pull)
	_pickup = GXDKPickup.new()
	_pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK
	_player.get_node("XROrigin3D/RightCollisionHand").add_child(_pickup)
	add_child(_player)
	_handler = _player.get_node("GXDKLocomotionHandler") as GXDKLocomotionHandler
	_origin = _player.get_node("XROrigin3D") as XROrigin3D
	if not _pull._get_configuration_warnings().is_empty():
		_failures.append("warnings: %s" % [_pull._get_configuration_warnings()])
	await _reset_player()

	await _check_one_hand()
	await _check_lift(true)
	await _check_lift(false)
	await _check_turn()
	await _check_scale()
	await _check_climb_wins()
	await _check_long_reach_wins()
	Bench.finish(get_tree(), "world_pull", _failures)


## One hand pulls back 50 cm: the player moves forwards 50 cm and stops dead on letting go.
func _check_one_hand() -> void:
	await _reset_player()
	_events.clear()
	var start := _player.global_position
	_sim.set_grip_locked(RIGHT, true)
	await _physics(3)
	if _handler.get_active_provider() != _pull:
		_failures.append("one hand: the pull does not take control (%s)" % _handler.get_active_provider())
	await _move_hand(RIGHT, Vector3(0, 0, 0.5), 25)
	await _physics(5)
	var moved := _player.global_position - start
	print("one hand: moved %s, events %s" % [moved, _events])
	if absf(moved.z + 0.5) > TOLERANCE or absf(moved.x) > TOLERANCE:
		_failures.append("one hand: the player moves %s, not 0.5 m forwards" % moved)
	_sim.set_grip_locked(RIGHT, false)
	await _physics(3)
	if _player.velocity.slide(Vector3.UP).length() > 0.05:
		_failures.append("one hand: the player keeps %s after letting go" % _player.velocity)
	if _handler.get_active_provider() != null or _pull.is_pulling():
		_failures.append("one hand: the pull keeps control after letting go")
	if _events != ["started 1", "ended"]:
		_failures.append("one hand: the signals are %s" % [_events])


## Pulling down 40 cm lifts the player (or not, with move_vertically off); letting go, it falls.
func _check_lift(vertical: bool) -> void:
	await _reset_player()
	_pull.move_vertically = vertical
	var start_y := _player.global_position.y
	_sim.set_grip_locked(RIGHT, true)
	await _physics(3)
	await _move_hand(RIGHT, Vector3(0, -0.4, 0), 20)
	await _physics(10)
	var top := _player.global_position.y - start_y
	_sim.set_grip_locked(RIGHT, false)
	await _physics(90)
	var after := _player.global_position.y - start_y
	print("lift (vertical %s): up %.3f m while holding, %.3f m after letting go" % [vertical,
		top, after])
	if vertical and absf(top - 0.4) > TOLERANCE:
		_failures.append("lift: the player rises %.3f m, not 0.4" % top)
	if not vertical and absf(top) > TOLERANCE:
		_failures.append("lift without move_vertically: the player rises %.3f m" % top)
	if absf(after) > TOLERANCE:
		_failures.append("lift (vertical %s): the player does not fall back (%.3f m)" % [vertical, after])
	_pull.move_vertically = true


## Both hands turn 30 degrees around their midpoint: the player turns 30 degrees the other way.
func _check_turn() -> void:
	await _reset_player()
	_events.clear()
	var yaw := _player.global_basis.get_euler().y
	_sim.set_grip_locked(LEFT, true)
	_sim.set_grip_locked(RIGHT, true)
	await _physics(3)
	var left := _sim.get_hand_transform(LEFT)
	var right := _sim.get_hand_transform(RIGHT)
	var mid := (left.origin + right.origin) * 0.5
	var steps := 20
	for i in steps:
		var turn := Basis(Vector3.UP, deg_to_rad(30.0) * (i + 1) / steps)
		var l := left
		l.origin = mid + turn * (left.origin - mid)
		var r := right
		r.origin = mid + turn * (right.origin - mid)
		_sim.set_hand_transform(LEFT, l)
		_sim.set_hand_transform(RIGHT, r)
		await _physics(1)
	await _physics(5)
	var turned := rad_to_deg(angle_difference(yaw, _player.global_basis.get_euler().y))
	print("turn: the player turns %.1f degrees, events %s" % [turned, _events])
	# The hands turn to the left (counterclockwise from above): the world stays, so the player
	# turns to the right.
	if absf(turned + 30.0) > 4.0:
		_failures.append("turn: the player turns %.1f degrees, not -30" % turned)
	if not _events.has("started 2"):
		_failures.append("turn: no two-hand pull (%s)" % [_events])
	_sim.set_grip_locked(LEFT, false)
	_sim.set_grip_locked(RIGHT, false)
	await _physics(3)


## Spreading both hands to twice their distance halves the world scale, within the limits.
func _check_scale() -> void:
	await _reset_player()
	_pull.two_hand_scale = true
	_pull.min_world_scale = 0.6
	_sim.set_grip_locked(LEFT, true)
	_sim.set_grip_locked(RIGHT, true)
	await _physics(3)
	var left := _sim.get_hand_transform(LEFT)
	var right := _sim.get_hand_transform(RIGHT)
	var mid := (left.origin + right.origin) * 0.5
	for i in 10:
		var f := 1.0 + 0.5 * (i + 1) / 10.0
		var l := left
		l.origin = mid + (left.origin - mid) * f
		var r := right
		r.origin = mid + (right.origin - mid) * f
		_sim.set_hand_transform(LEFT, l)
		_sim.set_hand_transform(RIGHT, r)
		await _physics(1)
	await _physics(3)
	var at_150 := _origin.world_scale
	for i in 10:
		var f := 1.5 + 1.5 * (i + 1) / 10.0
		var l := left
		l.origin = mid + (left.origin - mid) * f
		var r := right
		r.origin = mid + (right.origin - mid) * f
		_sim.set_hand_transform(LEFT, l)
		_sim.set_hand_transform(RIGHT, r)
		await _physics(1)
	await _physics(3)
	var at_300 := _origin.world_scale
	print("scale: %.3f with the hands 1.5 times apart, %.3f at 3 times (min 0.6)" % [at_150, at_300])
	if absf(at_150 - 1.0 / 1.5) > 0.03:
		_failures.append("scale: %.3f with the hands 1.5 times apart, not 0.667" % at_150)
	if absf(at_300 - 0.6) > 0.001:
		_failures.append("scale: %.3f past the limit, not 0.6" % at_300)
	_sim.set_grip_locked(LEFT, false)
	_sim.set_grip_locked(RIGHT, false)
	await _physics(3)
	_pull.two_hand_scale = false
	_origin.world_scale = 1.0


## A hand on a handhold grabs it and climbs: it does not pull.
func _check_climb_wins() -> void:
	await _reset_player()
	_events.clear()
	var bar := Bench.add_box(self, Vector3(0, 1.2, -0.7), Vector3(1.0, 0.06, 0.06),
		Color(0.6, 0.45, 0.35))
	bar.collision_layer = GXDKHandle.DEFAULT_LAYER
	_sim.set_hand_global_transform(RIGHT, Transform3D(Basis(), Vector3(0.0, 1.2, -0.66)))
	await _physics(15)
	_sim.set_grip_locked(RIGHT, true)
	await _physics(10)
	print("climb: holds %s, climbing %s, pulling %s" % [_pickup.get_picked_up(), _pickup.is_climbing(),
		_pull.is_pulling()])
	if not _pickup.is_climbing():
		_failures.append("climb: the hand does not climb the bar (holds %s)" % _pickup.get_picked_up())
	if _pull.is_pulling() or not _events.is_empty():
		_failures.append("climb: the hand pulls while it holds the bar (%s)" % [_events])
	_sim.set_grip_locked(RIGHT, false)
	await _physics(5)
	if _pickup.has_picked_up():
		_pickup.drop_held_object()
	bar.queue_free()


## The hand's long reach aims at a reachable body: the grip reaches it and does not pull; with
## nothing on the ray, the same grip pulls.
func _check_long_reach_wins() -> void:
	await _reset_player()
	var reach := GXDKLongReach.new()
	_player.get_node("XROrigin3D/RightCollisionHand").add_child(reach)
	await _physics(5)
	var body := RigidBody3D.new()
	body.collision_layer = GXDKPhysicsLayers.PICKABLE
	body.gravity_scale = 0.0
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(0.3, 0.3, 0.3)
	body.add_child(shape)
	var reachable := GXDKReachable.new()
	reachable.mode = GXDKReachable.Mode.HOLD_AT_RANGE
	body.add_child(reachable)
	# Placed before it enters the tree: added at the origin first, it would kick the player up.
	body.position = to_local(reach.global_position - reach.global_basis.z.normalized() * 1.0)
	add_child(body)
	await _physics(5)
	_events.clear()
	var candidate := reach.get_candidate()
	var start := _player.global_position
	_sim.set_grip_locked(RIGHT, true)
	await _physics(3)
	var reaching := reach.is_reaching()
	await _move_hand(RIGHT, Vector3(0, 0, 0.3), 15)
	var moved := _player.global_position.distance_to(start)
	print("long reach: candidate %s, reaching %s, pulling %s, player moved %.3f m, events %s" % [
		candidate == body, reaching, _pull.is_pulling(), moved, _events])
	if candidate != body:
		_failures.append("long reach: the body on the ray is no candidate (%s)" % candidate)
	if not reaching:
		_failures.append("long reach: the grip does not reach the body")
	if _pull.is_pulling() or not _events.is_empty() or moved > 0.05:
		_failures.append("long reach: the same grip also pulls (%s, moved %.3f m)" % [_events, moved])
	_sim.set_grip_locked(RIGHT, false)
	await _physics(5)
	body.queue_free()
	await _physics(5)
	_sim.reset_hands()
	await _physics(5)
	_sim.set_grip_locked(RIGHT, true)
	await _physics(3)
	var pulls := _pull.is_pulling()
	_sim.set_grip_locked(RIGHT, false)
	await _physics(3)
	print("long reach without a candidate: pulls %s" % pulls)
	if not pulls:
		_failures.append("long reach: without a candidate the grip does not pull")
	reach.queue_free()
	await _physics(3)


## Moves the hand by [param by] (in the head's space) over [param frames] physics frames.
func _move_hand(hand: int, by: Vector3, frames: int) -> void:
	var start := _sim.get_hand_transform(hand)
	for i in frames:
		var t := start
		t.origin += by * float(i + 1) / frames
		_sim.set_hand_transform(hand, t)
		await _physics(1)


func _reset_player() -> void:
	_sim.set_grip_locked(LEFT, false)
	_sim.set_grip_locked(RIGHT, false)
	await _physics(3)
	_player.global_transform = Transform3D()
	_player.velocity = Vector3.ZERO
	_sim.reset_hands()
	await _physics(40)
	if is_nan(_rest_y):
		_rest_y = _player.global_position.y
		print("the body rests at %.3f m from the floor" % _rest_y)


func _physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
