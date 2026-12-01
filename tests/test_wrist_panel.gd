#-------------------------------------------------------------------------------
# test_wrist_panel.gd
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

## Headless test of [GXDKWristPanel] with the GXDK player
## ([code]prefabs/gxdk_character_body_3d.tscn[/code]) and the [GXDKDesktopSimulator]: a panel on
## each hand (a small static body as its content). With the hands at rest it stays hidden and its
## body is out of the physics world; turning the palm towards the head shows it after the delay
## (a quick flick, or the back of the hand, does not); turning it away hides it after the
## delay; [member GXDKWristPanel.enabled] off hides it and [member GXDKWristPanel.always_show]
## shows it. The right hand's palm is its -X, the left one's +X.
## Usage: [code]res://tests/test_wrist_panel.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const PLAYER_SCENE := "res://addons/godot-xr-development-kit/prefabs/gxdk_character_body_3d.tscn"
const LEFT := GXDKDesktopSimulator.LEFT
const RIGHT := GXDKDesktopSimulator.RIGHT
## Where each hand goes, in the head's space (in front and below, like looking at a watch).
const HAND_POSITIONS := [Vector3(-0.12, -0.25, -0.35), Vector3(0.12, -0.25, -0.35)]

var _sim: GXDKDesktopSimulator
var _player: CharacterBody3D
var _panels: Array[GXDKWristPanel] = []
var _bodies: Array[StaticBody3D] = []
var _events: Array = []
var _failures: Array[String] = []


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(10, 0.1, 10), Color(0.35, 0.35, 0.38))
	_sim = GXDKDesktopSimulator.new()
	add_child(_sim)
	if not _sim.is_active():
		_failures.append("the simulator does not activate without XR")
		Bench.finish(get_tree(), "wrist_panel", _failures)
		return
	_player = (load(PLAYER_SCENE) as PackedScene).instantiate() as CharacterBody3D
	for side in 2:
		var hand := _player.get_node("XROrigin3D/LeftCollisionHand" if side == LEFT
			else "XROrigin3D/RightCollisionHand")
		var panel := GXDKWristPanel.new()
		panel.name = "WristPanel"
		panel.position_offset = Vector3(0.0, 0.05, 0.05)
		var body := StaticBody3D.new()
		body.collision_layer = 1 << 30
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.12, 0.08, 0.01)
		cs.shape = shape
		body.add_child(cs)
		body.add_child(Bench.box_mesh(shape.size, Color(0.2, 0.5, 0.8)))
		panel.add_child(body)
		var label := "left" if side == LEFT else "right"
		panel.panel_shown.connect(func() -> void: _events.append(label + " shown"))
		panel.panel_hidden.connect(func() -> void: _events.append(label + " hidden"))
		hand.add_child(panel)
		_panels.append(panel)
		_bodies.append(body)
	add_child(_player)
	_sim.reset_hands()
	await _physics(30)

	_check_state("at rest", [false, false])
	if not _events.is_empty():
		_failures.append("at rest the panels give %s" % [_events])
	for side in [LEFT, RIGHT]:
		await _check_side(side)
	await _check_switches()
	Bench.finish(get_tree(), "wrist_panel", _failures)


func _check_side(side: int) -> void:
	var label := "left" if side == LEFT else "right"
	var other := RIGHT if side == LEFT else LEFT
	_events.clear()
	# A quick flick: the palm faces the head for less than show_delay.
	_face_head(side, true)
	await _physics(6)
	_face_head(side, false)
	await _physics(30)
	if not _events.is_empty():
		_failures.append("a flick of the %s palm gives %s" % [label, _events])
	# The back of the hand towards the head does not show it.
	_face_head(side, true, true)
	await _physics(40)
	if _panels[side].is_shown():
		_failures.append("the back of the %s hand towards the head shows the panel" % label)
	_face_head(side, false)
	await _physics(30)
	_face_head(side, true)
	await _physics(10)
	if _panels[side].is_shown():
		_failures.append("the %s panel shows before show_delay" % label)
	await _physics(30)
	var shown := [false, false]
	shown[side] = true
	_check_state("%s palm towards the head" % label, shown)
	if _panels[other].is_palm_facing_head():
		_failures.append("the %s palm faces the head while it does not" % ("left" if other == LEFT
			else "right"))
	_face_head(side, false)
	await _physics(40)
	_check_state("%s palm away" % label, [false, false])
	if _events != [label + " shown", label + " hidden"]:
		_failures.append("the %s panel gives %s, not shown and hidden" % [label, _events])


func _check_switches() -> void:
	var panel := _panels[LEFT]
	_face_head(LEFT, true)
	await _physics(40)
	panel.enabled = false
	await _physics(20)
	if panel.is_shown():
		_failures.append("with enabled off the panel stays shown")
	panel.enabled = true
	_face_head(LEFT, false)
	await _physics(30)
	panel.always_show = true
	await _physics(40)
	if not panel.is_shown() or panel.get_amount() < 1.0:
		_failures.append("with always_show the panel does not show")
	panel.always_show = false
	await _physics(40)
	if panel.is_shown():
		_failures.append("after always_show the panel does not hide")


## Turns the hand so its palm (or its back, with [param back]) looks at the head, or puts it back
## at rest.
func _face_head(side: int, facing: bool, back := false) -> void:
	if not facing:
		_sim.reset_hands()
		return
	var pos: Vector3 = HAND_POSITIONS[side]
	var to_head := -pos.normalized()
	var palm_axis := to_head if (side == LEFT) != back else -to_head
	var y := (Vector3.UP - palm_axis * palm_axis.dot(Vector3.UP)).normalized()
	var basis := Basis(palm_axis, y, palm_axis.cross(y))
	_sim.set_hand_transform(side, Transform3D(basis, pos))


## Checks is_shown(), the amount, the visibility and whether the body is in the physics world.
func _check_state(label: String, shown: Array) -> void:
	for side in 2:
		var panel := _panels[side]
		var body := _bodies[side]
		var in_world := _body_in_world(body)
		print("%s: %s panel shown %s, amount %.2f, visible %s, in the physics world %s" % [label,
			"left" if side == LEFT else "right", panel.is_shown(), panel.get_amount(),
			body.visible, in_world])
		if panel.is_shown() != shown[side]:
			_failures.append("%s: the %s panel shown is %s" % [label,
				"left" if side == LEFT else "right", panel.is_shown()])
		if shown[side] and (panel.get_amount() < 1.0 or not body.visible or not in_world):
			_failures.append("%s: the shown panel is not complete (amount %.2f, visible %s, in "
				% [label, panel.get_amount(), body.visible] + "the world %s)" % in_world)
		if not shown[side] and (body.visible or in_world):
			_failures.append("%s: the hidden panel is visible (%s) or in the world (%s)" % [label,
				body.visible, in_world])


func _body_in_world(body: StaticBody3D) -> bool:
	var query := PhysicsPointQueryParameters3D.new()
	query.position = body.global_position
	query.collision_mask = body.collision_layer
	for hit in get_world_3d().direct_space_state.intersect_point(query):
		if hit.collider == body:
			return true
	return false


func _physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
