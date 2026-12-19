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
## [constant GXDKCues.UNSNAPPED].[br]
## 4. A wide panel whose zone needs both hands ([member GXDKSnapZone.pull_hands_required] 2, patch
## P52), with a left hand too: welded, one hand gets no "more hands" cue; unwelded, one hand alone
## pulling 25 cm neither moves it nor frees it, and gets [signal GXDKSnapZone.pull_needs_more_hands]
## and [constant GXDKCues.PULL_NEEDS_HANDS] when it grabs and again when it has pulled the whole
## distance; with both hands the pull is the smaller of the two (one hand still gives 0), letting
## go with one hand puts it back to 0 and the panel back in its place; both hands past the distance
## release it into both hands (primary and secondary, no grab again).
## Usage: [code]res://tests/test_snap_zone_pull.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")

const PANEL := Vector3(0.3, 0.3, 0.04)
const ZONE := Vector3(0.3, 1.0, -0.45)
const IDLE := Vector3(0.25, 1.2, -0.1)
const DISTANCE := 0.15
const FOLLOW := 0.02
# The panel that needs both hands, and where each hand holds it (from its centre).
const WIDE := Vector3(0.5, 0.3, 0.04)
const WIDE_ZONE := Vector3(-0.3, 1.0, -0.45)
const WIDE_GRIP := 0.15
const LEFT_IDLE := Vector3(-0.25, 1.2, -0.1)

var _tracker: XRControllerTracker
var _player: Node3D
var _origin: Node3D
var _pickup: GXDKPickup
var _left_pickup: GXDKPickup
var _left_tracker: XRControllerTracker
var _reach: GXDKLongReach
var _zone: GXDKSnapZone
var _panel: RigidBody3D
var _wide_zone: GXDKSnapZone
var _wide: RigidBody3D
var _failures: Array[String] = []
# [pose, grip] of the right hand, and of the left one (it only grips in the last test).
var _input := [Transform3D(Basis.looking_at(Vector3.FORWARD, Vector3.UP), IDLE), 0.0]
var _left := [Transform3D(Basis.looking_at(Vector3.FORWARD, Vector3.UP), LEFT_IDLE), 0.0]
# Signals of the zone, and the cues of the panel.
var _started := 0
var _stopped := 0
var _released := 0
var _progress: Array[float] = []
var _pulls := 0
var _unsnaps := 0
var _needs_cues := 0
# pull_needs_more_hands of the wide panel's zone, as [held, required].
var _needs: Array = []
# Where the palm (the pickup) is in the controller's space, of each hand.
var _palm := Vector3.ZERO
var _left_palm := Vector3.ZERO


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.35, 0.35, 0.38))
	Bench.desktop_camera(self)
	_player = Bench.make_player(0)
	var hand := _player.get_node("XROrigin3D/RightCollisionHand")
	_pickup = GXDKPickup.new()
	_pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK
	hand.add_child(_pickup)
	# On the left hand, which does not grip until the wide panel: only asked whether it could reach
	# the panel (removed before the left hand grips).
	_reach = GXDKLongReach.new()
	_player.get_node("XROrigin3D/LeftCollisionHand").add_child(_reach)
	_left_pickup = GXDKPickup.new()
	_left_pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK
	_player.get_node("XROrigin3D/LeftCollisionHand").add_child(_left_pickup)
	add_child(_player)
	_origin = _player.get_node("XROrigin3D")
	_tracker = Bench.new_controller_tracker(1)
	_left_tracker = Bench.new_controller_tracker(0)
	_apply_input()
	XRServer.add_tracker(_tracker)
	XRServer.add_tracker(_left_tracker)
	_panel = _make_panel(Vector3(-0.8, 0.5, -0.8), PANEL, [0.0])
	_panel.name = "Panel"
	_wide = _make_panel(Vector3(0.8, 0.5, -1.2), WIDE, [-WIDE_GRIP, WIDE_GRIP])
	_wide.name = "WidePanel"
	_wide_zone = GXDKSnapZone.new()
	_wide_zone.detection_mask = GXDKPhysicsLayers.PICKABLE
	_wide_zone.radius = 0.05
	_wide_zone.initial_body = _wide
	_wide_zone.recapture_delay = 1.0
	_wide_zone.pull_release_distance = DISTANCE
	_wide_zone.pull_direction = Vector3.BACK
	_wide_zone.pull_follow = FOLLOW
	_wide_zone.pull_hands_required = 2
	_wide_zone.pull_needs_more_hands.connect(
		func(_body: PhysicsBody3D, held: int, required: int) -> void: _needs.append([held, required]))
	add_child(_wide_zone)
	_wide_zone.global_position = WIDE_ZONE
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
	_left[0] = Transform3D(Bench.palm_toward(Vector3.FORWARD, Vector3.UP, 0), LEFT_IDLE)
	await _frames(60)
	_palm = _pickup.get_controller_target().affine_inverse() * _pickup.global_position
	_left_palm = _left_pickup.get_controller_target().affine_inverse() * _left_pickup.global_position
	# The wall behind the panel (out of the pickup's mask), once the hand is in front of it.
	Bench.add_box(self, Vector3(0, ZONE.y, ZONE.z - PANEL.z * 0.5 - 0.03), Vector3(1.6, 2.0, 0.06),
		Color(0.6, 0.58, 0.55))
	await _test_locked()
	await _test_short_pull()
	await _test_tear_off()
	await _test_two_hands()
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


# 4. A wide panel that needs both hands: one hand is told so, both pull it free into both hands.
func _test_two_hands() -> void:
	# The left hand grips now: the long reach goes first, so its grip only grabs up close.
	_reach.queue_free()
	_started = 0
	_stopped = 0
	_released = 0
	_pulls = 0
	_unsnaps = 0
	_progress.clear()
	_wide_zone.pull_started.connect(func(_body: PhysicsBody3D, _by: GXDKPickup) -> void:
		_started += 1)
	_wide_zone.pull_stopped.connect(func(_body: PhysicsBody3D) -> void: _stopped += 1)
	_wide_zone.pull_progress.connect(func(_body: PhysicsBody3D, f: float) -> void:
		_progress.append(f))
	_wide_zone.released.connect(func(_body: Node) -> void: _released += 1)
	var keeps := _wide_zone.keeps_grabbed_body()
	var initial := GXDKSnapZone.captured_by(_wide) == _wide_zone

	# Welded: one hand gets no "more hands" cue.
	_wide_zone.grab_locked = true
	await _grab_with(1, _wide_pose(1))
	await _frames(10)
	var welded := [_needs.size(), _needs_cues]
	await _let_go_with(1)
	_wide_zone.grab_locked = false

	# One hand alone: told when it grabs and when it has pulled the whole distance; nothing moves.
	await _grab_with(1, _wide_pose(1))
	await _frames(5)
	var on_grab := [_needs.duplicate(), _needs_cues, _wide_zone.get_pull_pickups().size()]
	await _move(Vector3(0, 0, 0.25), Vector3.ZERO, 25)
	var alone := [_needs.size(), _needs_cues, _wide_zone.get_pull_fraction(),
		GXDKSnapZone.captured_by(_wide) == _wide_zone, _released]
	var alone_moved := _wide.global_position.distance_to(WIDE_ZONE)
	await _let_go_with(1)
	var alone_stopped := _stopped

	# Both hands: the smaller pull counts, and letting go with one puts it back to 0.
	_needs.clear()
	_needs_cues = 0
	await _grab_with(1, _wide_pose(1))
	await _grab_with(0, _wide_pose(0))
	var hands := _wide_zone.get_pull_pickups()
	var both_held := [hands.size() == 2 and hands[0] == _pickup and hands[1] == _left_pickup,
		_needs.size()]
	await _move(Vector3(0, 0, 0.1), Vector3.ZERO, 15)
	var one_pulls := _wide_zone.get_pull_fraction()
	await _move(Vector3.ZERO, Vector3(0, 0, 0.09), 15)
	var both_pull := _wide_zone.get_pull_fraction()
	var gave_way := _wide.global_position.z - WIDE_ZONE.z
	await _let_go_with(0)
	var after_one := [_wide_zone.get_pull_fraction(), _needs.duplicate(), _needs_cues,
		GXDKSnapZone.captured_by(_wide) == _wide_zone, _wide.global_position.distance_to(WIDE_ZONE)]
	await _let_go_with(1)

	# Both hands past the distance: free, held by both.
	await _grab_with(1, _wide_pose(1))
	await _grab_with(0, _wide_pose(0))
	var regrabbed := [false]
	var on_pick := func(_by: GXDKPickup, _what: PhysicsBody3D) -> void: regrabbed[0] = true
	_pickup.picked_up.connect(on_pick)
	_left_pickup.picked_up.connect(on_pick)
	_pulls = 0
	await _move(Vector3(0, 0, 0.25), Vector3(0, 0, 0.25), 25)
	await _frames(30)
	_pickup.picked_up.disconnect(on_pick)
	_left_pickup.picked_up.disconnect(on_pick)
	var free := [GXDKSnapZone.captured_by(_wide) == null, _released,
		GXDKPickup.picked_up_by(_wide, GXDKPickup.PickedUpByMode.PRIMARY) == _pickup,
		GXDKPickup.picked_up_by(_wide, GXDKPickup.PickedUpByMode.SECONDARY) == _left_pickup,
		regrabbed[0], _wide.freeze, _pickup.is_climbing() or _left_pickup.is_climbing()]
	var out := _wide.global_position.z - WIDE_ZONE.z
	await _let_go_with(0)
	await _let_go_with(1)
	var expected := 0.09 / DISTANCE
	print("two hands: keeps %s, captured %s; welded, one hand [needs, cues] %s; alone on grab "
		% [keeps, initial, welded] + "[needs, cues, hands] %s, pulled 25 cm [needs, cues, "
		% [on_grab] + "fraction, captured, released] %s, moved %.4f m, stopped %d; both "
		% [alone, alone_moved, alone_stopped] + "[hands in order, needs] %s, one pulls 10 cm "
		% [both_held] + "%.2f, both 9 cm %.2f (%.2f), gave way %.4f m; one lets go [fraction, "
		% [one_pulls, both_pull, expected, gave_way] + "needs, cues, captured, from its place] "
		+ "%s; torn off [free, released, primary right, secondary left, grabbed again, frozen, "
		% [after_one] + "climbing] %s, %.3f m out, %d pulls, started %d" % [free, out, _pulls,
		_started])
	if not keeps or not initial:
		_failures.append("two hands: keeps %s, captured at the start %s" % [keeps, initial])
	if welded != [0, 0]:
		_failures.append("two hands: welded, one hand got [needs, cues] %s" % [welded])
	if on_grab != [[[1, 2]], 1, 1]:
		_failures.append("two hands: one hand grabbing gives [needs, cues, hands] %s" % [on_grab])
	if alone != [2, 2, 0.0, true, 0] or alone_moved > 0.002 or alone_stopped != 2:
		_failures.append("two hands: one hand pulling 25 cm gives [needs, cues, fraction, captured, "
			+ "released] %s, moved %.4f m, stopped %d" % [alone, alone_moved, alone_stopped])
	if both_held != [true, 1] or one_pulls > 0.05 or absf(both_pull - expected) > 0.1 \
			or gave_way < FOLLOW * expected * 0.5:
		_failures.append("two hands: both [hands, needs] %s, one pulls %.2f, both %.2f (%.2f), "
			% [both_held, one_pulls, both_pull, expected] + "gave way %.4f m" % gave_way)
	if after_one[0] != 0.0 or after_one[1] != [[1, 2], [1, 2]] or after_one[2] != 2 \
			or not after_one[3] or after_one[4] > 0.001:
		_failures.append("two hands: one hand letting go gives [fraction, needs, cues, captured, "
			+ "from its place] %s" % [after_one])
	if free != [true, 1, true, true, false, false, false] or out < 0.18 or _pulls < 3:
		_failures.append("two hands: torn off [free, released, primary, secondary, regrabbed, "
			+ "frozen, climbing] %s, %.3f m out, %d pulls" % [free, out, _pulls])


# Brings the hand to the panel's grab point and grips.
func _grab() -> void:
	await _grab_with(1, _grab_pose(), _panel)


# Brings hand [param side] (0 left, 1 right) to [param pose] from 20 cm in front, and grips
# [param body].
func _grab_with(side: int, pose: Transform3D, body: RigidBody3D = null) -> void:
	var hand: Array = _left if side == 0 else _input
	hand[0] = Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.2))
	await _frames(20)
	for i in 20:
		hand[0] = Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.2 * (1.0 - (i + 1) / 20.0)))
		await _frames(1)
	await _frames(5)
	hand[1] = 1.0
	await _frames(10)
	var pickup := _left_pickup if side == 0 else _pickup
	if not body:
		body = _wide
	if pickup.get_picked_up() != body:
		_failures.append("could not grab %s with the %s hand" % [body.name,
			"left" if side == 0 else "right"])


# Moves the hand [param by] from the grab point, in [param frames], and waits a little.
func _pull(by: Vector3, frames: int) -> void:
	await _move(by, Vector3.ZERO, frames)


# Moves the right hand [param right] and the left one [param left], in [param frames].
func _move(right: Vector3, left: Vector3, frames: int) -> void:
	var from: Array[Vector3] = [(_input[0] as Transform3D).origin, (_left[0] as Transform3D).origin]
	for i in frames:
		var t := (i + 1) / float(frames)
		_input[0] = Transform3D((_input[0] as Transform3D).basis, from[0] + right * t)
		_left[0] = Transform3D((_left[0] as Transform3D).basis, from[1] + left * t)
		await _frames(1)
	await _frames(10)


func _let_go() -> void:
	await _let_go_with(1)


func _let_go_with(side: int) -> void:
	var hand: Array = _left if side == 0 else _input
	hand[1] = 0.0
	await _frames(10)
	hand[0] = _forward_pose(LEFT_IDLE if side == 0 else IDLE)
	await _frames(20)


# A panel of [param size] with a GXDKGrabPoint per hand at each of [param grips] (x from its centre;
# one: the right hand only).
func _make_panel(center: Vector3, size: Vector3, grips: Array) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.collision_layer = GXDKPhysicsLayers.PICKABLE
	body.collision_mask = 3
	body.mass = 1.0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	body.add_child(Bench.box_mesh(size, Color(0.5, 0.5, 0.55)))
	for i in grips.size():
		var left: bool = grips.size() > 1 and i == 0
		var point := GXDKGrabPoint.new()
		point.left_hand = left
		point.right_hand = not left
		var x := Vector3.FORWARD if left else Vector3.BACK
		var y := Vector3.UP
		point.transform = Transform3D(Basis(x, y, x.cross(y)),
			Vector3(grips[i], 0, size.z * 0.5 + 0.045))
		body.add_child(point)
	var reachable := GXDKReachable.new()
	reachable.mode = GXDKReachable.Mode.HOLD_AT_RANGE
	body.add_child(reachable)
	var cues := GXDKCues.new()
	cues.cue_played.connect(func(event: GXDKCues.Event, _by: Node) -> void:
		if event == GXDKCues.Event.PULL:
			_pulls += 1
		elif event == GXDKCues.Event.UNSNAPPED:
			_unsnaps += 1
		elif event == GXDKCues.Event.PULL_NEEDS_HANDS:
			_needs_cues += 1)
	body.add_child(cues)
	add_child(body)
	body.global_position = center
	return body


# The controller pose with the palm 3 cm in front of the panel, facing it.
func _grab_pose() -> Transform3D:
	var basis := Bench.palm_toward(Vector3.FORWARD, Vector3.UP)
	var palm := ZONE + Vector3(0, 0, PANEL.z * 0.5 + 0.03)
	return Transform3D(basis, palm - basis * _palm)


# The same for hand [param side] (0 left, 1 right) on the wide panel.
func _wide_pose(side: int) -> Transform3D:
	var basis := Bench.palm_toward(Vector3.FORWARD, Vector3.UP, side)
	var palm := WIDE_ZONE + Vector3(-WIDE_GRIP if side == 0 else WIDE_GRIP, 0, WIDE.z * 0.5 + 0.03)
	return Transform3D(basis, palm - basis * (_left_palm if side == 0 else _palm))


func _forward_pose(at: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(Vector3.FORWARD, Vector3.UP), at)


func _frames(frames: int) -> void:
	await Bench.physics_frames(get_tree(), frames, _apply_input)


func _apply_input() -> void:
	Bench.set_grip_pose(_tracker, _origin, _input[0])
	_tracker.set_input(&"grip", _input[1])
	_tracker.set_input(&"grip_click", _input[1] > 0.5)
	Bench.set_grip_pose(_left_tracker, _origin, _left[0])
	_left_tracker.set_input(&"grip", _left[1])
	_left_tracker.set_input(&"grip_click", _left[1] > 0.5)
