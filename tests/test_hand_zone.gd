#-------------------------------------------------------------------------------
# test_hand_zone.gd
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

## Headless test of [GXDKHandZone] (fork issue #49), of the named cues of [GXDKCues] (#50, #52)
## and of a [GXDKPressButton] on a wall:[br]
## 1. The avatar's right hand ([GXDKCollisionHand]) comes into a zone: entered, progress between
## 0 and 1, held once after [member GXDKHandZone.hold_time] and exited when it leaves; its
## [GXDKCues] plays [code]hand_entered[/code], [code]hand_held[/code] and [code]hand_exited[/code].
## [br]
## 2. With [member GXDKHandZone.max_speed], a hand that keeps moving inside is not held; once
## still, it is.[br]
## 2b. With [member GXDKHandZone.min_speed] (fork issue #102), a still hand does not advance the
## hold and a moving one does; resting again pauses it without starting it over, and
## [method GXDKHandZone.get_hand_speed] reports the stroke.[br]
## 3. [method GXDKCues.play_named] with a [GXDKCue] and without one, with
## [constant GXDKCues.CUSTOM] in [signal GXDKCues.cue_played] and no configuration warning.[br]
## 4. A [GXDKPressButton] turned to face +Z (on a wall) is pressed by a tip in the
## [code]gxdk_fingertip[/code] group coming from the front, not from behind, and its [GXDKCues]
## plays [code]button_pressed[/code] and [code]button_released[/code].
## Usage: [code]res://tests/test_hand_zone.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const IDLE := Vector3(0.25, 1.0, -0.2)
const STEP := Vector3(0.0, 0.0, -0.3)

var _tracker: XRControllerTracker
var _origin: Node3D
var _hand: Node3D
var _names: Array[StringName] = []
var _zone_events: Array[String] = []
var _failures: Array[String] = []
var _pose := Transform3D(Basis(), IDLE)
var _target := Vector3.ZERO


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.35, 0.35, 0.38))
	var player := Bench.make_player(0)
	add_child(player)
	_origin = player.get_node("XROrigin3D")
	_hand = player.get_node("XROrigin3D/RightCollisionHand")
	_tracker = Bench.add_controller_tracker(1)
	Bench.add_controller_tracker(0)
	# The hand only follows the controller once its pose changes: move it in place, then wait.
	await _move(Vector3.ZERO)
	await _settle()
	# Where the hand ends after _move(STEP): near the body the avatar holds it lower, so the zone
	# goes where it was measured, not at the hand's position plus STEP.
	await _move(STEP)
	await _settle()
	_target = _hand.global_position
	await _move(-STEP)
	await _settle()
	print("hand at %s, inside the zones at %s" % [_hand.global_position, _target])
	await _test_zone()
	await _test_rest()
	await _test_stroke()
	_test_named()
	await _test_wall_button()
	Bench.finish(get_tree(), "hand_zone", _failures)


# 1. Enter, hold, leave.
func _test_zone() -> void:
	var zone := _make_zone(0.5, 0.0)
	await _move(STEP)
	var after_enter := [_zone_events.duplicate(), zone.has_hand(_hand)]
	await _physics(5)
	var progress := zone.get_progress(_hand)
	await _physics(30)
	var after_hold := _zone_events.duplicate()
	var names_inside := _names.duplicate()
	await _move(-STEP)
	print("zone: entering %s, progress %.2f, after the hold %s, after leaving %s; cues %s"
		% [after_enter, progress, after_hold, _zone_events, _names])
	if after_enter != [["entered"], true]:
		_failures.append("zone: entering gives %s" % [after_enter])
	if progress <= 0.0 or progress >= 1.0:
		_failures.append("zone: progress during the hold is %.2f" % progress)
	if after_hold != ["entered", "held"]:
		_failures.append("zone: after the hold time %s" % [after_hold])
	if _zone_events != ["entered", "held", "exited"]:
		_failures.append("zone: after leaving %s" % [_zone_events])
	if names_inside != [GXDKCues.HAND_ENTERED, GXDKCues.HAND_HELD] \
			or _names != [GXDKCues.HAND_ENTERED, GXDKCues.HAND_HELD, GXDKCues.HAND_EXITED]:
		_failures.append("zone: named cues %s" % [_names])
	zone.queue_free()
	await _physics(5)


# 2. With max_speed the hand has to rest.
func _test_rest() -> void:
	var zone := _make_zone(0.3, 0.05)
	await _move(STEP)
	var x := _pose.origin.x
	for i in 40:
		_pose.origin.x = x + (0.02 if i % 2 == 0 else -0.02)
		_apply_pose()
		await _physics(1)
	var moving := _zone_events.duplicate()
	_pose.origin.x = x
	_apply_pose()
	await _physics(40)
	print("rest: moving inside %s; still %s" % [moving, _zone_events])
	if moving != ["entered"]:
		_failures.append("rest: a moving hand gives %s" % [moving])
	if _zone_events != ["entered", "held"]:
		_failures.append("rest: a still hand gives %s" % [_zone_events])
	await _move(-STEP)
	zone.queue_free()
	await _physics(5)


# 2b. With min_speed only the time the hand moves counts (stroking).
func _test_stroke() -> void:
	var zone := _make_zone(0.4, 0.0)
	zone.min_speed = 0.3
	await _move(STEP)
	# The hand may still be arriving for a few frames: from then on, resting adds nothing.
	await _physics(10)
	var arrived := zone.get_progress(_hand)
	await _physics(30)
	var still := [_zone_events.duplicate(), zone.get_progress(_hand) - arrived]
	await _stroke(12)
	var stroking := [_zone_events.duplicate(), zone.get_progress(_hand), zone.get_hand_speed()]
	await _physics(30)
	var paused := zone.get_progress(_hand)
	await _stroke(30)
	print("stroke: still %s; stroking %s; resting again %.2f; after more strokes %s" % [still,
		stroking, paused, _zone_events])
	if still[0] != ["entered"] or absf(still[1]) > 0.001 or arrived > 0.2:
		_failures.append("stroke: a still hand gives %s" % [still])
	if stroking[0] != ["entered"] or stroking[1] <= 0.0 or stroking[1] >= 1.0 \
			or stroking[2] < 0.3:
		_failures.append("stroke: stroking gives %s" % [stroking])
	if absf(paused - stroking[1]) > 0.05:
		_failures.append("stroke: resting changes the progress from %.2f to %.2f" % [stroking[1],
			paused])
	if _zone_events != ["entered", "held"]:
		_failures.append("stroke: after stroking long enough %s" % [_zone_events])
	await _move(-STEP)
	zone.queue_free()
	await _physics(5)


# Moves the hand side to side inside the zone for [param frames] physics frames.
func _stroke(frames: int) -> void:
	var x := _pose.origin.x
	for i in frames:
		_pose.origin.x = x + (0.02 if i % 2 == 0 else -0.02)
		_apply_pose()
		await _physics(1)
	_pose.origin.x = x
	_apply_pose()
	await _physics(1)


# 3. play_named with and without a GXDKCue.
func _test_named() -> void:
	var holder := Node3D.new()
	add_child(holder)
	var cues := GXDKCues.new()
	var cue := GXDKCue.new()
	cue.amplitude = 0.8
	cue.sound = AudioStreamWAV.new()
	cues.custom_cues = {&"leaning": cue}
	holder.add_child(cues)
	var events: Array = []
	cues.cue_played.connect(func(event: GXDKCues.Event, _by: Node) -> void: events.append(event))
	_names.clear()
	cues.custom_cue_played.connect(func(n: StringName, _by: Node) -> void: _names.append(n))
	cues.play_named(&"leaning", _hand)
	cues.play_named(&"charging", _hand)
	var warnings := cues._get_configuration_warnings()
	print("named: %s, events %s, warnings %s" % [_names, events, warnings])
	if _names != [&"leaning", &"charging"] \
			or events != [GXDKCues.Event.CUSTOM, GXDKCues.Event.CUSTOM]:
		_failures.append("named: %s, events %s" % [_names, events])
	if not warnings.is_empty():
		_failures.append("named: a GXDKCues with custom cues warns about its parent")
	holder.queue_free()


# 4. A button on a wall, pressed along its local -Y (world -Z).
func _test_wall_button() -> void:
	var button := GXDKPressButton.new()
	button.position = Vector3(0.0, 1.2, -1.0)
	button.basis = Basis(Vector3.RIGHT, PI * 0.5)
	add_child(button)
	var cues := GXDKCues.new()
	button.add_child(cues)
	_names.clear()
	cues.custom_cue_played.connect(func(n: StringName, _by: Node) -> void: _names.append(n))
	var presses: Array[String] = []
	button.pressed.connect(func(_by: Node3D) -> void: presses.append("pressed"))
	button.released.connect(func(_by: Node3D) -> void: presses.append("released"))
	var tip := Node3D.new()
	tip.add_to_group(&"gxdk_fingertip")
	add_child(tip)
	var top := button.global_position
	var front := button.global_transform.basis.y.normalized()
	# From behind: never presses.
	await _slide(tip, top - front * 0.03, top + front * 0.004)
	var from_behind := presses.duplicate()
	tip.global_position = top + front * 0.05
	await _physics(5)
	await _slide(tip, top + front * 0.03, top - front * 0.009)
	var pressed := [presses.duplicate(), button.button_pressed, button.get_offset()]
	await _slide(tip, tip.global_position, top + front * 0.05)
	await _physics(20)
	print("wall button (front %s): from behind %s; from the front %s; after %s; cues %s" % [front,
		from_behind, pressed, presses, _names])
	if not from_behind.is_empty():
		_failures.append("wall button: pressed from behind %s" % [from_behind])
	if pressed[0] != ["pressed"] or not pressed[1] or pressed[2] < 0.006:
		_failures.append("wall button: from the front gives %s" % [pressed])
	if presses != ["pressed", "released"]:
		_failures.append("wall button: after releasing %s" % [presses])
	if _names != [GXDKCues.BUTTON_PRESSED, GXDKCues.BUTTON_RELEASED]:
		_failures.append("wall button: named cues %s" % [_names])
	tip.queue_free()
	button.queue_free()


# A zone where the hand ends after _move(STEP), with a GXDKCues child.
func _make_zone(hold: float, max_speed: float) -> GXDKHandZone:
	var zone := GXDKHandZone.new()
	zone.radius = 0.08
	zone.hold_time = hold
	zone.max_speed = max_speed
	add_child(zone)
	zone.global_position = _target
	var cues := GXDKCues.new()
	zone.add_child(cues)
	_zone_events.clear()
	_names.clear()
	zone.hand_entered.connect(func(h: Node3D) -> void: _record(h, "entered"))
	zone.hand_held.connect(func(h: Node3D) -> void: _record(h, "held"))
	zone.hand_exited.connect(func(h: Node3D) -> void: _record(h, "exited"))
	cues.custom_cue_played.connect(func(n: StringName, _by: Node) -> void: _names.append(n))
	return zone


func _record(hand: Node3D, what: String) -> void:
	if hand == _hand:
		_zone_events.append(what)


# Moves the right controller by [param delta] in 10 physics frames, then lets it settle.
func _move(delta: Vector3) -> void:
	var from := _pose.origin
	for i in 10:
		_pose.origin = from + delta * ((i + 1) / 10.0)
		_apply_pose()
		await _physics(1)
	await _physics(5)


# Waits until the hand stops moving (it takes a while to reach the controller at the start).
func _settle() -> void:
	var last := _hand.global_position
	for i in 300:
		await _physics(5)
		if _hand.global_position.distance_to(last) < 0.0005:
			return
		last = _hand.global_position
	_failures.append("the hand does not settle")


func _slide(tip: Node3D, from: Vector3, to: Vector3) -> void:
	for i in 20:
		tip.global_position = from.lerp(to, (i + 1) / 20.0)
		await _physics(1)
	await _physics(3)


func _apply_pose() -> void:
	Bench.set_grip_pose(_tracker, _origin, _pose)


func _physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
