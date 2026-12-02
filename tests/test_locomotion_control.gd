#-------------------------------------------------------------------------------
# test_locomotion_control.gd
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

## Headless test of one movement at a time in [GXDKLocomotionHandler] (patch P20) with the GXDK
## player ([code]prefabs/gxdk_character_body_3d.tscn[/code]), a [GXDKWalkMovement] moved with the
## [GXDKDesktopSimulator]'s keys and a [GXDKPickup] on the right hand. It checks that a provider
## with a higher priority that takes control pauses the walk (and gives it back on release), that
## a lower one does not, that [member GXDKLocomotionHandler.locomotion_enabled] off stops the walk
## while the body stays on the floor, that holding a static handhold (climbing) and aiming a
## [GXDKTeleport] take control by themselves, that a provider added by code under the teleport's
## hand is turned off while it aims (patch P32), and that [signal
## GXDKLocomotionHandler.active_provider_changed] reports each change.
## Usage: [code]res://tests/test_locomotion_control.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const PLAYER_SCENE := "res://addons/gxdk_advance/prefabs/gxdk_character_body_3d.tscn"
const RIGHT := GXDKDesktopSimulator.RIGHT
const PICKUP_MASK := GXDKPhysicsLayers.PICKUP_MASK
## Physics frames of each walking stretch (half a second at 60 Hz: 1.25 m at 2.5 m/s).
const WALK_FRAMES := 30
## Least distance that counts as walking, and most that counts as standing still.
const WALKED := 0.9
const STILL := 0.1

var _sim: GXDKDesktopSimulator
var _player: CharacterBody3D
var _handler: GXDKLocomotionHandler
var _walk: GXDKWalkMovement
var _pickup: GXDKPickup
var _teleport: GXDKTeleport
var _changes: Array = []
var _enabled_changes: Array = []
var _failures: Array[String] = []


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(30, 0.1, 30), Color(0.35, 0.35, 0.38))
	_sim = GXDKDesktopSimulator.new()
	add_child(_sim)
	if not _sim.is_active():
		_failures.append("the simulator does not activate without XR")
		Bench.finish(get_tree(), "locomotion_control", _failures)
		return
	_player = (load(PLAYER_SCENE) as PackedScene).instantiate() as CharacterBody3D
	_walk = GXDKWalkMovement.new()
	_walk.name = "GXDKWalkMovement"
	_player.add_child(_walk)
	var hand := _player.get_node("XROrigin3D/RightCollisionHand")
	_pickup = GXDKPickup.new()
	_pickup.collision_mask = PICKUP_MASK
	hand.add_child(_pickup)
	_teleport = GXDKTeleport.new()
	_teleport.collision_mask = 1 << 31
	_player.get_node("XROrigin3D/LeftCollisionHand").add_child(_teleport)
	add_child(_player)
	_handler = _player.get_node("GXDKLocomotionHandler") as GXDKLocomotionHandler
	_handler.active_provider_changed.connect(func(p: Node) -> void: _changes.append(p))
	_handler.locomotion_enabled_changed.connect(func(e: bool) -> void: _enabled_changes.append(e))
	await _physics(60)

	await _check_walks("at the start", true)
	await _check_priority()
	await _check_disabled()
	await _check_teleport()
	await _check_teleport_code_provider()
	await _check_climbing()
	Bench.finish(get_tree(), "locomotion_control", _failures)


## A provider with priority 5 takes control: the walk pauses; released, it walks again. One with
## priority -1 does not pause it.
func _check_priority() -> void:
	var cutscene := GXDKMovementProvider.new()
	cutscene.name = "Cutscene"
	cutscene.priority = 5
	_player.add_child(cutscene)
	_changes.clear()
	cutscene.take_control()
	if not cutscene.has_control() or _handler.get_active_provider() != cutscene:
		_failures.append("take_control() does not give control to the provider")
	if not _walk.is_paused():
		_failures.append("the walk is not paused while a priority 5 provider has control")
	await _check_walks("with a priority 5 provider in control", false)
	cutscene.release_control()
	if _changes != [cutscene, null]:
		_failures.append("active_provider_changed gives %s, not [cutscene, null]" % [_changes])
	await _check_walks("after the release", true)

	var low := GXDKMovementProvider.new()
	low.priority = -1
	_player.add_child(low)
	low.take_control()
	if _walk.is_paused():
		_failures.append("a priority -1 provider pauses the walk")
	await _check_walks("with a priority -1 provider in control", true)
	low.release_control()
	# Freeing a provider with control gives it back.
	cutscene.take_control()
	cutscene.queue_free()
	low.queue_free()
	await _physics(2)
	if _handler.get_active_provider() != null:
		_failures.append("a freed provider keeps control")


## locomotion_enabled off: the walk stops and the body stays on the floor (gravity and the
## GXDKRaycastBody keep working).
func _check_disabled() -> void:
	var y0 := _player.global_position.y
	_handler.locomotion_enabled = false
	if not _walk.is_paused():
		_failures.append("the walk is not paused with locomotion_enabled off")
	await _check_walks("with locomotion_enabled off", false)
	var dy := _player.global_position.y - y0
	print("locomotion off: the body moves %.3f m vertically" % dy)
	if absf(dy) > 0.02:
		_failures.append("with locomotion_enabled off the body leaves the floor (%.3f m)" % dy)
	_handler.locomotion_enabled = true
	if _enabled_changes != [false, true]:
		_failures.append("locomotion_enabled_changed gives %s" % [_enabled_changes])
	await _check_walks("with locomotion_enabled on again", true)


## A teleport that aims takes control; when it ends, it gives it back.
func _check_teleport() -> void:
	_changes.clear()
	_teleport.teleport_started.emit()
	if _handler.get_active_provider() != _teleport:
		_failures.append("a teleport that aims does not take control")
	await _check_walks("while aiming a teleport", false)
	_teleport.teleport_cancelled.emit()
	if _changes != [_teleport, null]:
		_failures.append("the teleport gives %s, not [teleport, null]" % [_changes])
	_handler.teleport_takes_control = false
	_teleport.teleport_started.emit()
	if _handler.get_active_provider() != null:
		_failures.append("with teleport_takes_control off the teleport takes control")
	_teleport.teleport_cancelled.emit()
	_handler.teleport_takes_control = true


## P32: a walk added by code under the teleport's hand after _ready (no owner), with
## teleport_takes_control off so only the teleport stops it: while the teleport aims it is turned
## off and does not move the player; when the aim is cancelled it is on again.
func _check_teleport_code_provider() -> void:
	_walk.enabled = false
	var hand_walk := GXDKWalkMovement.new()
	hand_walk.name = "CodeWalk"
	_teleport.get_parent().add_child(hand_walk)
	await _physics(2)
	await _check_walks("with a walk added by code", true)
	_handler.teleport_takes_control = false
	_teleport._teleport_start()
	if hand_walk.enabled:
		_failures.append("a provider added by code stays enabled while the teleport aims")
	await _check_walks("with a walk added by code while aiming a teleport", false)
	_teleport._teleport_cancel()
	if not hand_walk.enabled:
		_failures.append("a provider added by code stays disabled after the aim")
	await _check_walks("with a walk added by code after the aim", true)
	_handler.teleport_takes_control = true
	hand_walk.queue_free()
	_walk.enabled = true
	await _physics(2)


## Holding a StaticBody3D bar with the right hand: the pickup climbs and takes control, the walk
## pauses; a provider with a higher priority pauses the climbing too.
func _check_climbing() -> void:
	_sim.reset_hands()
	await _physics(20)
	var bar := StaticBody3D.new()
	bar.collision_layer = GXDKHandle.DEFAULT_LAYER
	var cs := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.04
	cs.shape = shape
	bar.add_child(cs)
	var hand_pose := _sim.get_hand_global_transform(RIGHT)
	add_child(bar)
	bar.global_position = hand_pose.origin + Vector3(0, 0, -0.06)
	await _physics(10)
	_changes.clear()
	_sim.set_grip_locked(RIGHT, true)
	await _physics(10)
	print("climbing: holds the bar %s, is_climbing %s" % [GXDKPickup.picked_up_by(bar) != null,
		_pickup.is_climbing()])
	if not _pickup.is_climbing():
		_failures.append("holding a StaticBody3D, is_climbing() is false")
	elif _handler.get_active_provider() != _pickup:
		_failures.append("climbing does not take control (%s)" % _handler.get_active_provider())
	if not _walk.is_paused():
		_failures.append("the walk is not paused while climbing")
	await _check_walks("while climbing", false)

	var mantle := GXDKMovementProvider.new()
	mantle.priority = 30
	_player.add_child(mantle)
	mantle.take_control()
	if _handler.get_active_provider() != mantle:
		_failures.append("a priority 30 provider does not take control from climbing")
	mantle.release_control()
	mantle.queue_free()

	_sim.set_grip_locked(RIGHT, false)
	await _physics(10)
	if _pickup.is_climbing() or _handler.get_active_provider() != null:
		_failures.append("after letting go, climbing keeps control")
	if _changes.is_empty() or _changes[0] != _pickup or _changes[-1] != null:
		_failures.append("climbing gives %s in active_provider_changed" % [_changes])
	_sim.reset_hands()
	await _physics(10)
	await _check_walks("after climbing", true)


## Holds W for WALK_FRAMES and checks that it walks (or does not).
func _check_walks(label: String, should_walk: bool) -> void:
	var start := _player.global_position
	_hold_key(KEY_W, true)
	await _physics(WALK_FRAMES)
	_hold_key(KEY_W, false)
	await _physics(10)
	var moved := _player.global_position - start
	moved.y = 0.0
	print("%s: walks %.3f m" % [label, moved.length()])
	if should_walk and moved.length() < WALKED:
		_failures.append("%s it does not walk (%.3f m)" % [label, moved.length()])
	elif not should_walk and moved.length() > STILL:
		_failures.append("%s it walks %.3f m" % [label, moved.length()])


func _hold_key(key: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = key
	e.physical_keycode = key
	e.pressed = pressed
	Input.parse_input_event(e)


func _physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
