#-------------------------------------------------------------------------------
# test_hand_inspector.gd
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

## Headless test of [GXDKHandInspector] (and patch P23) with the GXDK player
## ([code]prefabs/gxdk_character_body_3d.tscn[/code]) and the [GXDKDesktopSimulator]: a
## [GXDKPointer] on the right hand aiming at an area, a [GXDKPickup] on the left hand next to a box
## with a [GXDKGrabPoint], and a [GXDKSnapZone] holding another box. It checks the report per hand
## (pointing at, near, holding with its grab point, overrides with priority) and of the snap zone,
## the monitors in the debugger's [i]GXDK[/i] group, the text and the headset overlay, and the
## editor's debugger view fed with the report.
## Usage: [code]res://tests/test_hand_inspector.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const PLAYER_SCENE := "res://addons/godot-xr-development-kit/prefabs/gxdk_character_body_3d.tscn"
const VIEW_SCRIPT := \
	"res://addons/godot-xr-development-kit/editor/hand_inspector/gxdk_hand_inspector_view.gd"
const LEFT := GXDKDesktopSimulator.LEFT
const RIGHT := GXDKDesktopSimulator.RIGHT

var _sim: GXDKDesktopSimulator
var _player: CharacterBody3D
var _inspector: GXDKHandInspector
var _left_hand: GXDKCollisionHand
var _box: RigidBody3D
var _changes := 0
var _failures: Array[String] = []


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(10, 0.1, 10), Color(0.35, 0.35, 0.38))
	_sim = GXDKDesktopSimulator.new()
	add_child(_sim)
	if not _sim.is_active():
		_failures.append("the simulator does not activate without XR")
		Bench.finish(get_tree(), "hand_inspector", _failures)
		return
	_player = (load(PLAYER_SCENE) as PackedScene).instantiate() as CharacterBody3D
	_left_hand = _player.get_node("XROrigin3D/LeftCollisionHand") as GXDKCollisionHand
	var pickup := GXDKPickup.new()
	pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK
	_left_hand.add_child(pickup)
	var pointer := GXDKPointer.new()
	_player.get_node("XROrigin3D/RightCollisionHand").add_child(pointer)
	add_child(_player)
	_inspector = GXDKHandInspector.new()
	_inspector.update_interval = 0.05
	_inspector.report_changed.connect(func(_r: Dictionary) -> void: _changes += 1)
	add_child(_inspector)
	_sim.reset_hands()
	await _physics(30)

	# A panel (an area) 0.8 m along the right pointer's ray, facing it.
	var panel := Area3D.new()
	panel.name = "Panel"
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.6, 0.6, 0.02)
	cs.shape = shape
	panel.add_child(cs)
	add_child(panel)
	var dir := -pointer.global_basis.z.normalized()
	var up := Vector3.UP if absf(dir.y) < 0.9 else Vector3.BACK
	panel.global_transform = Transform3D(Basis.looking_at(dir, up),
		pointer.global_position + dir * 0.8)
	# A box with a grab point next to the left hand.
	var left_pose := _sim.get_hand_global_transform(LEFT)
	_box = _add_box("Box", left_pose.origin + Vector3(0, 0, -0.05))
	var grab_point := GXDKGrabPoint.new()
	grab_point.name = "Handle"
	_box.add_child(grab_point)
	# A snap zone holding a battery, far from the hands.
	var zone := GXDKSnapZone.new()
	zone.name = "Slot"
	add_child(zone)
	zone.global_position = Vector3(1.5, 1.0, -1.0)
	var battery := _add_box("Battery", Vector3(1.5, 1.0, -1.0))
	zone.capture_node(battery)
	var empty_zone := GXDKSnapZone.new()
	empty_zone.name = "EmptySlot"
	add_child(empty_zone)
	empty_zone.global_position = Vector3(-1.5, 1.0, -1.0)
	await _physics(20)

	var report := _inspector.update_report()
	print(GXDKHandInspector.report_to_text(report))
	var left := _hand(report, "left")
	var right := _hand(report, "right")
	_expect(right, "pointing_at", "Panel", "the right hand")
	_expect(left, "near", "Box", "the left hand")
	_expect(left, "holding", "", "the left hand before grabbing")
	_expect_zones(report, {"Slot": "Battery", "EmptySlot": ""})
	_expect_numbers({"hands_pointing": 1, "hands_near": 1, "hands_holding": 0,
		"snap_zones_total": 2, "snap_zones_filled": 1})

	# Grab the box and add an override of the game's own with priority 5.
	_sim.set_grip_locked(LEFT, true)
	await _physics(20)
	var marker := Node3D.new()
	marker.name = "Lever"
	add_child(marker)
	_left_hand.add_target_override(marker, 5)
	await _physics(5)
	report = _inspector.update_report()
	print(GXDKHandInspector.report_to_text(report))
	left = _hand(report, "left")
	_expect(left, "holding", "Box", "the left hand")
	_expect(left, "grab_point", "Handle", "the left hand")
	_expect(left, "near", "", "the left hand while holding")
	var overrides: Array = left.get("overrides", [])
	if overrides != [{"target": "Lever", "priority": 5}, {"target": "Box", "priority": 1}]:
		_failures.append("the left hand's overrides are %s, not Lever [5] and Box [1]"
			% [overrides])
	_expect_numbers({"hands_pointing": 1, "hands_near": 0, "hands_holding": 1,
		"snap_zones_total": 2, "snap_zones_filled": 1})
	if Performance.get_custom_monitor("GXDK/hands_holding") != 1:
		_failures.append("the GXDK/hands_holding monitor gives %s"
			% Performance.get_custom_monitor("GXDK/hands_holding"))
	if _changes < 2:
		_failures.append("report_changed was emitted %d times" % _changes)
	var text := _inspector.get_text()
	if not "holds Box by Handle" in text or not "Slot: Battery" in text:
		_failures.append("the text does not say what is held and snapped:\n" + text)

	# The overlay in front of the camera.
	_inspector.show_overlay = true
	await _physics(5)
	var camera := get_viewport().get_camera_3d()
	var overlay: Label3D = null
	for node in camera.get_children(true) if camera else []:
		if node is Label3D:
			overlay = node
	if not overlay or not overlay.visible or overlay.text != text:
		_failures.append("the overlay is not under the camera with the text (%s)" % overlay)
	_inspector.show_overlay = false
	if overlay and overlay.visible:
		_failures.append("the overlay stays visible with show_overlay off")

	# The editor's debugger view with the report.
	var view: Control = (load(VIEW_SCRIPT) as GDScript).new()
	add_child(view)
	view.set_report(report)
	var shown: String = view.get_text()
	print("debugger view:\n", shown)
	if not "Box" in shown or not "Handle" in shown or not "Lever [5]" in shown \
			or not "Battery" in shown:
		_failures.append("the debugger view does not show the report:\n" + shown)
	view.queue_free()

	_left_hand.remove_target_override(marker)
	_sim.set_grip_locked(LEFT, false)
	await _physics(10)
	Bench.finish(get_tree(), "hand_inspector", _failures)


func _add_box(box_name: String, pos: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = box_name
	body.collision_layer = GXDKPhysicsLayers.PICKABLE
	body.gravity_scale = 0.0
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.08, 0.08, 0.08)
	cs.shape = shape
	body.add_child(cs)
	body.add_child(Bench.box_mesh(shape.size, Color(0.7, 0.5, 0.2)))
	add_child(body)
	body.global_position = pos
	return body


func _hand(report: Dictionary, side: String) -> Dictionary:
	for hand: Dictionary in report.hands:
		if hand.side == side:
			return hand
	_failures.append("the report has no %s hand" % side)
	return {}


func _expect(hand: Dictionary, key: String, value: String, label: String) -> void:
	if hand.get(key, null) != value:
		_failures.append("%s: %s is %s, not '%s'" % [label, key, hand.get(key, null), value])


func _expect_zones(report: Dictionary, zones: Dictionary) -> void:
	var got := {}
	for zone: Dictionary in report.snap_zones:
		got[zone.zone] = zone.holding
	if got != zones:
		_failures.append("the snap zones are %s, not %s" % [got, zones])


func _expect_numbers(numbers: Dictionary) -> void:
	var got := GXDKHandInspector.report_numbers(_inspector.get_report())
	if got != numbers:
		_failures.append("the monitors give %s, not %s" % [got, numbers])


func _physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
