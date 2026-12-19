#-------------------------------------------------------------------------------
# test_snap_zone_pull.gd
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

## Headless test of the pull to release of [GXDKSnapZone] (patch P51): a panel on a wall, captured
## by [member GXDKSnapZone.initial_body], grabbed with the GXDK right hand, a fake controller and a
## [GXDKPickup]:[br]
## 1. [member GXDKSnapZone.grab_locked]: the hand holds the panel, pulling 25 cm neither moves it
## nor the player (no climbing), nothing reports progress, and a [GXDKLongReach] does not take it
## from afar. Letting go leaves it captured ([signal GXDKSnapZone.pull_stopped]).[br]
## 2. Unlocked, a pull below [member GXDKSnapZone.pull_release_distance]: sideways it does not count
## ([member GXDKSnapZone.pull_direction]); outwards it reports its fraction, the panel gives way
## ([member GXDKSnapZone.pull_follow]) and stays captured; letting go puts it back in its place.
## [br]
## 3. A pull past the distance: the zone releases it into the same hand (no grab again), the hand
## moves it as a dynamic pickup, and [GXDKCues] played [constant GXDKCues.PULL] pulses and one
## [constant GXDKCues.UNSNAPPED].
## Usage: [code]res://tests/test_snap_zone_pull.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")

const PANEL := Vector3(0.3, 0.3, 0.04)
const ZONE := Vector3(0.3, 1.0, -0.45)
const IDLE := Vector3(0.25, 1.2, -0.1)
const DISTANCE := 0.15
const FOLLOW := 0.02

var _tracker: XRControllerTracker
var _player: Node3D
var _origin: Node3D
var _pickup: GXDKPickup
var _reach: GXDKLongReach
var _zone: GXDKSnapZone
var _panel: RigidBody3D
var _failures: Array[String] = []
# [pose, grip].
var _input := [Transform3D(Basis.looking_at(Vector3.FORWARD, Vector3.UP), IDLE), 0.0]
# Signals of the zone, and the cues of the panel.
var _started := 0
var _stopped := 0
var _released := 0
var _progress: Array[float] = []
var _pulls := 0
var _unsnaps := 0
# Where the palm (the pickup) is in the controller's space.
var _palm := Vector3.ZERO


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.35, 0.35, 0.38))
	Bench.desktop_camera(self)
	_player = Bench.make_player(0)
	var hand := _player.get_node("XROrigin3D/RightCollisionHand")
	_pickup = GXDKPickup.new()
	_pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK
	hand.add_child(_pickup)
	# On the left hand, without a tracker: only asked whether it could reach the panel.
	_reach = GXDKLongReach.new()
	_player.get_node("XROrigin3D/LeftCollisionHand").add_child(_reach)
	add_child(_player)
	_origin = _player.get_node("XROrigin3D")
	_tracker = Bench.new_controller_tracker(1)
	_apply_input()
	XRServer.add_tracker(_tracker)
	_panel = _make_panel(Vector3(-0.8, 0.5, -0.8))
	_zone = GXDKSnapZone.new()
	_zone.detection_mask = GXDKPhysicsLayers.PICKABLE
	_zone.radius = 0.05
	_zone.initial_body = _panel
	_zone.recapture_delay = 1.0
	_zone.grab_locked = true
	_zone.pull_release_distance = DISTANCE
	_zone.pull_direction = Vector3.BACK
	_zone.pull_follow = FOLLOW
	_zone.pull_started.connect(func(_body: PhysicsBody3D, _by: GXDKPickup) -> void: _started += 1)
	_zone.pull_stopped.connect(func(_body: PhysicsBody3D) -> void: _stopped += 1)
	_zone.pull_progress.connect(func(_body: PhysicsBody3D, f: float) -> void: _progress.append(f))
	_zone.released.connect(func(_body: Node) -> void: _released += 1)
	add_child(_zone)
	_zone.global_position = ZONE
	# The palm's offset, with the hand still in the grab's orientation.
	_input[0] = Transform3D(Bench.palm_toward(Vector3.FORWARD, Vector3.UP), IDLE)
	await _frames(60)
	_palm = _pickup.get_controller_target().affine_inverse() * _pickup.global_position
	# The wall behind the panel (out of the pickup's mask), once the hand is in front of it.
	Bench.add_box(self, ZONE - Vector3(0, 0, PANEL.z * 0.5 + 0.03), Vector3(1.0, 2.0, 0.06),
		Color(0.6, 0.58, 0.55))
	await _test_locked()
	await _test_short_pull()
	await _test_tear_off()
	Bench.finish(get_tree(), "snap_zone_pull", _failures)


# 1. Welded: held, but it neither moves nor comes free, and nothing reaches it from afar.
func _test_locked() -> void:
	var captured := GXDKSnapZone.captured_by(_panel) == _zone
	var reachable := _reach._reachable_body(_panel, ZONE) != null
	_zone.grab_locked = false
	_zone.pull_release_distance = 0.0
	var free_reachable := _reach._reachable_body(_panel, ZONE) != null
	_zone.grab_locked = true
	_zone.pull_release_distance = DISTANCE
	await _grab()
	var player_at := _player.global_position
	await _pull(Vector3(0, 0, 0.25), 25)
	var held := [_pickup.get_picked_up() == _panel, GXDKSnapZone.captured_by(_panel) == _zone,
		_zone.get_pull_pickup() == _pickup]
	var moved := _panel.global_position.distance_to(ZONE)
	var player_moved := _player.global_position.distance_to(player_at)
	var climbing := _pickup.is_climbing()
	await _let_go()
	var after := [GXDKSnapZone.captured_by(_panel) == _zone, _stopped, _released]
	print("locked: captured %s, reachable from afar %s (free zone %s); held [held, captured, "
		% [captured, reachable, free_reachable] + "pulled by it] %s; pulled 25 cm the panel moved "
		% [held] + "%.4f m, the player %.4f m, climbing %s; started %d, progress %s; let go "
		% [moved, player_moved, climbing, _started, _progress] + "[captured, stopped, released] %s"
		% [after])
	if not captured or reachable or not free_reachable:
		_failures.append("locked: captured %s, reachable %s, free zone reachable %s" % [captured,
			reachable, free_reachable])
	if held != [true, true, true] or moved > 0.002 or player_moved > 0.01 or climbing:
		_failures.append("locked: held %s, panel moved %.4f m, player %.4f m, climbing %s" % [held,
			moved, player_moved, climbing])
	if _started != 1 or not _progress.is_empty() or after != [true, 1, 0]:
		_failures.append("locked: started %d, progress %s, after letting go %s" % [_started,
			_progress, after])


# 2. Unwelded, pulled less than the distance: it gives way, then goes back.
func _test_short_pull() -> void:
	_zone.grab_locked = false
	_progress.clear()
	await _grab()
	await _pull(Vector3(0.2, 0, 0), 20)
	var sideways := _zone.get_pull_fraction()
	await _pull(Vector3(0, 0, 0.09), 15)
	var fraction := _zone.get_pull_fraction()
	var gave_way := _panel.global_position.z - ZONE.z
	var held := [_pickup.get_picked_up() == _panel, GXDKSnapZone.captured_by(_panel) == _zone]
	await _let_go()
	var back := _panel.global_position.distance_to(ZONE)
	var after := [GXDKSnapZone.captured_by(_panel) == _zone, _stopped, _released]
	var expected := 0.09 / DISTANCE
	print("short pull: sideways 20 cm fraction %.2f; outwards 9 cm fraction %.2f (%.2f), gave way "
		% [sideways, fraction, expected] + "%.4f m, [held, captured] %s, %d progress signals; "
		% [gave_way, held, _progress.size()] + "let go %.4f m from its place, [captured, stopped, "
		% back + "released] %s" % [after])
	if sideways > 0.05 or absf(fraction - expected) > 0.1:
		_failures.append("short pull: fraction sideways %.2f, outwards %.2f (%.2f)" % [sideways,
			fraction, expected])
	if held != [true, true] or gave_way < FOLLOW * expected * 0.5 or gave_way > FOLLOW * 1.01:
		_failures.append("short pull: [held, captured] %s, gave way %.4f m" % [held, gave_way])
	if _progress.is_empty() or back > 0.001 or after != [true, 2, 0]:
		_failures.append("short pull: progress %s, %.4f m from its place, after %s" % [_progress,
			back, after])


# 3. Pulled past the distance: free in the same hand, with the pull cues.
func _test_tear_off() -> void:
	_pulls = 0
	_unsnaps = 0
	await _grab()
	var regrabbed := [false]
	var on_pick := func(_by: GXDKPickup, _what: PhysicsBody3D) -> void: regrabbed[0] = true
	_pickup.picked_up.connect(on_pick)
	await _pull(Vector3(0, 0, 0.25), 25)
	await _frames(30)
	_pickup.picked_up.disconnect(on_pick)
	var state := [GXDKSnapZone.captured_by(_panel) == null, _released,
		_pickup.get_picked_up() == _panel, regrabbed[0], _panel.freeze, _pickup.is_climbing()]
	# The panel came with the hand (25 cm out).
	var out := _panel.global_position.z - ZONE.z
	await _let_go()
	print("tear off: [free, released, still held, grabbed again, frozen, climbing] %s; the panel "
		% [state] + "%.3f m out; cues: %d pulls, %d unsnapped" % [out, _pulls, _unsnaps])
	if state != [true, 1, true, false, false, false]:
		_failures.append("tear off: [free, released, held, regrabbed, frozen, climbing] %s"
			% [state])
	if out < 0.18:
		_failures.append("tear off: the panel did not follow the hand (%.3f m out)" % out)
	if _pulls < 3 or _unsnaps != 1:
		_failures.append("tear off: cues %d pulls, %d unsnapped" % [_pulls, _unsnaps])


# Brings the hand to the panel's grab point and grips.
func _grab() -> void:
	var pose := _grab_pose()
	_input[0] = Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.2))
	await _frames(20)
	for i in 20:
		_input[0] = Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.2 * (1.0 - (i + 1) / 20.0)))
		await _frames(1)
	await _frames(5)
	_input[1] = 1.0
	await _frames(10)
	if _pickup.get_picked_up() != _panel:
		_failures.append("could not grab the panel")


# Moves the hand [param by] from the grab point, in [param frames], and waits a little.
func _pull(by: Vector3, frames: int) -> void:
	var from: Vector3 = (_input[0] as Transform3D).origin
	var basis: Basis = (_input[0] as Transform3D).basis
	for i in frames:
		_input[0] = Transform3D(basis, from + by * (i + 1) / float(frames))
		await _frames(1)
	await _frames(10)


func _let_go() -> void:
	_input[1] = 0.0
	await _frames(10)
	_input[0] = _forward_pose(IDLE)
	await _frames(20)


func _make_panel(center: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.collision_layer = GXDKPhysicsLayers.PICKABLE
	body.collision_mask = 3
	body.mass = 1.0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = PANEL
	cs.shape = shape
	body.add_child(cs)
	body.add_child(Bench.box_mesh(PANEL, Color(0.5, 0.5, 0.55)))
	var point := GXDKGrabPoint.new()
	point.left_hand = false
	var x := Vector3.BACK
	var y := Vector3.UP
	point.transform = Transform3D(Basis(x, y, x.cross(y)), Vector3(0, 0, PANEL.z * 0.5 + 0.045))
	body.add_child(point)
	var reachable := GXDKReachable.new()
	reachable.mode = GXDKReachable.Mode.HOLD_AT_RANGE
	body.add_child(reachable)
	var cues := GXDKCues.new()
	cues.cue_played.connect(func(event: GXDKCues.Event, _by: Node) -> void:
		if event == GXDKCues.Event.PULL:
			_pulls += 1
		elif event == GXDKCues.Event.UNSNAPPED:
			_unsnaps += 1)
	body.add_child(cues)
	add_child(body)
	body.global_position = center
	return body


# The controller pose with the palm 3 cm in front of the panel, facing it.
func _grab_pose() -> Transform3D:
	var basis := Bench.palm_toward(Vector3.FORWARD, Vector3.UP)
	var palm := ZONE + Vector3(0, 0, PANEL.z * 0.5 + 0.03)
	return Transform3D(basis, palm - basis * _palm)


func _forward_pose(at: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(Vector3.FORWARD, Vector3.UP), at)


func _frames(frames: int) -> void:
	await Bench.physics_frames(get_tree(), frames, _apply_input)


func _apply_input() -> void:
	Bench.set_grip_pose(_tracker, _origin, _input[0])
	_tracker.set_input(&"grip", _input[1])
	_tracker.set_input(&"grip_click", _input[1] > 0.5)
