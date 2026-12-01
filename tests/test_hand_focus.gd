#-------------------------------------------------------------------------------
# test_hand_focus.gd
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

## Headless test of [GXDKHandFocus] (fork issue #22) with the GXDK right hand, a fake controller
## and a [GXDKPickup], a [GXDKPointer], a [GXDKTeleport] and a [GXDKFingertipTouch] on that hand:
## [br]
## 1. The laser only shows while the pointer aims at a [GXDKUI2Din3D]; a trigger press on it
## clicks its [Button] once and, while pressed, the pickup and the teleport are off.[br]
## 2. Reaching a box turns the pointer off although it aims at the panel; holding the box turns
## the pointer and the teleport off, the teleport button does not start a teleport (also not
## after dropping, patch P17), and dropping with the trigger pressed does not click the panel
## until the trigger is released.[br]
## 3. While the teleport aims, the pickup and the pointer are off; cancelling it gives them back.
## [br]
## 4. [method GXDKHandFocus.lock_to] keeps only the pointer, also next to the box;
## [method GXDKHandFocus.unlock] frees the hand.[br]
## 5. Game functions (fork issue #47): a ready one in [constant GXDKHandFocus.CUSTOM_GROUP]
## takes the focus from the pointer; a busy one turns off the pickup, the teleport, the pointer and
## the other game function; [method GXDKHandFocus.lock_to] with [constant Function.CUSTOM] keeps
## only them.[br]
## 6. A pointer the game turns off stays off (no laser, no focus) until the game turns it on.[br]
## 7. The fingertip before the pickup (fork issue #53): with a box within reach the fingertip
## stays on; over a [GXDKPressButton] next to the box, or in front of a panel, the fingertip has
## the focus and the pickup is off (the grip does not grab the box), and the button is pressed;
## holding the box turns the fingertip off and the button is not pressed.
## Usage: [code]res://tests/test_hand_focus.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")

## Centre of the table's top face.
const TABLE := Vector3(0.3, 0.75, -0.45)
const BOX := Vector3(0.1, 0.12, 0.1)
const IDLE := Vector3(0.25, 1.0, -0.1)
const F := GXDKHandFocus.Function
## Top of the button of test 7, next to its box.
const BUTTON := TABLE + Vector3(-0.1, 0.06, 0.05)

var _tracker: XRControllerTracker
var _origin: Node3D
var _pickup: GXDKPickup
var _pointer: GXDKPointer
var _teleport: GXDKTeleport
var _tip: GXDKFingertipTouch
var _focus: GXDKHandFocus
var _panel: GXDKUI2Din3D
var _hand: Node
var _clicks := [0]
var _teleports: Array[String] = []
var _failures: Array[String] = []
# [pose, grip, trigger, teleport button].
var _input := [Transform3D(Basis.looking_at(Vector3.FORWARD, Vector3.UP), IDLE), 0.0, 0.0, false]


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.35, 0.35, 0.38))
	Bench.add_box(self, TABLE - Vector3(0, 0.375, 0), Vector3(0.5, 0.75, 0.5),
		Color(0.55, 0.42, 0.3))
	Bench.desktop_camera(self)
	var player := Bench.make_player(0)
	var hand := player.get_node("XROrigin3D/RightCollisionHand")
	_hand = hand
	_pickup = GXDKPickup.new()
	_pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK
	hand.add_child(_pickup)
	_pointer = GXDKPointer.new()
	hand.add_child(_pointer)
	_teleport = GXDKTeleport.new()
	# Nothing to land on: a second click cancels instead of moving the player.
	_teleport.collision_mask = 1 << 31
	hand.add_child(_teleport)
	_tip = GXDKFingertipTouch.new()
	hand.add_child(_tip)
	_focus = GXDKHandFocus.new()
	hand.add_child(_focus)
	add_child(player)
	_origin = player.get_node("XROrigin3D")
	_teleport.teleport_started.connect(func() -> void: _teleports.append("started"))
	_teleport.teleport_cancelled.connect(func() -> void: _teleports.append("cancelled"))
	_teleport.teleport_done.connect(func() -> void: _teleports.append("done"))
	# Like Bench.add_controller_tracker(), but the first value of a button emits its release: give
	# them before the hand listens, or that release of the teleport button toggles a teleport on.
	_tracker = XRControllerTracker.new()
	_tracker.name = &"right_hand"
	_tracker.hand = XRPositionalTracker.TRACKER_HAND_RIGHT
	_apply_input()
	XRServer.add_tracker(_tracker)
	_make_panel()
	await _frames(40)
	if not _teleports.is_empty() or not _teleport.enabled or not _pickup.enabled:
		_failures.append("start: teleports %s, teleport %s, pickup %s" % [_teleports,
			_teleport.enabled, _pickup.enabled])
	await _test_laser()
	await _test_grab()
	await _test_teleport()
	await _test_lock()
	await _test_custom()
	await _test_touch_first()
	await _test_game_switch()
	Bench.finish(get_tree(), "hand_focus", _failures)


# 1. Laser only on the panel, and a click.
func _test_laser() -> void:
	_hide_panel()
	await _frames(10)
	var laser_away := _pointer.show_laser
	var focus_away := _focus.get_focus()
	await _aim_panel()
	var laser_on := _pointer.show_laser
	var focus_on := _focus.get_focus()
	_input[2] = 1.0
	await _frames(10)
	var busy := [_focus.get_focus(), _pickup.enabled, _teleport.enabled]
	_input[2] = 0.0
	await _frames(10)
	print("laser: away %s (focus %s), on the panel %s (focus %s); pressing [focus, pickup, "
		% [laser_away, _name(focus_away), laser_on, _name(focus_on)]
		+ "teleport] %s; %d clicks" % [busy, _clicks[0]])
	if laser_away or focus_away != F.NONE:
		_failures.append("laser: it shows without a target (focus %s)" % _name(focus_away))
	if not laser_on or focus_on != F.POINTER:
		_failures.append("laser: it does not show on the panel (focus %s)" % _name(focus_on))
	if busy != [F.POINTER, false, false]:
		_failures.append("laser: pressing gives focus %s, pickup %s, teleport %s" % [
			_name(busy[0]), busy[1], busy[2]])
	if _clicks[0] != 1:
		_failures.append("laser: the Button is clicked %d times (expected 1)" % _clicks[0])
	if not _pickup.enabled or not _teleport.enabled:
		_failures.append("laser: the pickup or the teleport stay off after the release")
	_clicks[0] = 0


# 2. Grabbing wins over the pointer; holding turns off the pointer and the teleport.
func _test_grab() -> void:
	var box := _make_box(TABLE + Vector3(0, 0, 0))
	var pose := _grab_pose(box)
	_input[0] = Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.2))
	await _frames(20)
	for i in 20:
		_input[0] = Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.2 * (1.0 - (i + 1) / 20.0)))
		await _frames(1)
	await _aim_panel()
	var reach := [_pickup.get_closest_body() == box, _focus.get_focus(), _pointer.enabled,
		_pointer.show_laser]
	_input[1] = 1.0
	await _frames(25)
	_input[0] = Transform3D(pose.basis, pose.origin + Vector3(0, 0.05, 0))
	await _frames(15)
	var holding := [_pickup.get_picked_up() == box, _focus.get_focus(), _pointer.enabled,
		_teleport.enabled]
	_teleports.clear()
	await _click_teleport()
	var teleport_held := _teleports.duplicate()
	# Trigger pressed while holding, drop, and aim at the panel: no click until released.
	_input[2] = 1.0
	await _frames(10)
	_input[1] = 0.0
	await _frames(5)
	# The dropped box out of reach, so that the grab is not ready any more.
	box.global_position = TABLE + Vector3(-1.5, 0, 0)
	_input[0] = _forward_pose(IDLE)
	await _frames(30)
	await _aim_panel()
	var after_drop := [_pickup.has_picked_up(), _pointer.enabled, _clicks[0], _teleports.duplicate()]
	_input[2] = 0.0
	await _frames(10)
	var released := [_pointer.enabled, _pointer.show_laser, _clicks[0]]
	print("grab: reaching [closest, focus, pointer, laser] %s; holding [held, focus, pointer, "
		% [reach] + "teleport] %s; teleport click while holding %s" % [holding, teleport_held])
	print("grab: after the drop with the trigger [held, pointer, clicks, teleports] %s; "
		% [after_drop]
		+ "released [pointer, laser, clicks] %s" % [released])
	if reach != [true, F.GRAB, false, false]:
		_failures.append("grab: reaching the box gives closest %s, focus %s, pointer %s, laser %s"
			% [reach[0], _name(reach[1]), reach[2], reach[3]])
	if holding != [true, F.GRAB, false, false]:
		_failures.append("grab: holding gives held %s, focus %s, pointer %s, teleport %s"
			% [holding[0], _name(holding[1]), holding[2], holding[3]])
	if not teleport_held.is_empty():
		_failures.append("grab: the teleport button while holding gives %s" % [teleport_held])
	if after_drop != [false, false, 0, []]:
		_failures.append("grab: after the drop with the trigger pressed: held %s, pointer %s, "
			% [after_drop[0], after_drop[1]] + "%d clicks, teleports %s" % [after_drop[2],
			after_drop[3]])
	if released != [true, true, 0]:
		_failures.append("grab: after releasing the trigger: pointer %s, laser %s, %d clicks"
			% released)
	box.queue_free()
	_clicks[0] = 0
	await _frames(10)


# 3. The teleport owns the hand while it aims.
func _test_teleport() -> void:
	_teleports.clear()
	await _click_teleport()
	var aiming := [_teleports.duplicate(), _focus.get_focus(), _pickup.enabled, _pointer.enabled]
	await _click_teleport()
	var after := [_teleports.duplicate(), _focus.get_focus(), _pickup.enabled, _pointer.enabled]
	print("teleport [events, focus, pickup, pointer]: aiming %s; after %s" % [aiming, after])
	if aiming != [["started"], F.TELEPORT, false, false]:
		_failures.append("teleport: aiming gives %s, focus %s, pickup %s, pointer %s"
			% [aiming[0], _name(aiming[1]), aiming[2], aiming[3]])
	if after[0] != ["started", "cancelled"] or after[2] != true or after[3] != true:
		_failures.append("teleport: after the second click %s, pickup %s, pointer %s"
			% [after[0], after[2], after[3]])


# 4. Locked to the pointer.
func _test_lock() -> void:
	var box := _make_box(TABLE)
	var pose := _grab_pose(box)
	_input[0] = Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.2))
	await _frames(20)
	_focus.lock_to(F.POINTER)
	_input[0] = pose
	await _frames(20)
	await _aim_panel()
	var locked := [_focus.get_focus(), _pickup.enabled, _teleport.enabled, _pointer.enabled,
		_pointer.show_laser]
	_teleports.clear()
	await _click_teleport()
	var teleport_locked := _teleports.duplicate()
	_focus.unlock()
	await _frames(10)
	var free := [_focus.get_focus(), _pickup.enabled, _teleport.enabled, _pointer.enabled]
	print("lock [focus, pickup, teleport, pointer, laser]: locked %s, teleport click %s; " % [locked,
		teleport_locked] + "unlocked %s" % [free])
	if locked != [F.POINTER, false, false, true, true] or not teleport_locked.is_empty():
		_failures.append("lock: focus %s, pickup %s, teleport %s, pointer %s, laser %s, teleport "
			% [_name(locked[0]), locked[1], locked[2], locked[3], locked[4]]
			+ "click %s" % [teleport_locked])
	if free != [F.GRAB, true, true, false]:
		_failures.append("lock: unlocked next to the box gives focus %s, pickup %s, teleport %s, "
			% [_name(free[0]), free[1], free[2]] + "pointer %s" % free[3])
	_input[0] = _forward_pose(IDLE)
	box.queue_free()
	await _frames(20)


# 5. The game's own functions.
func _test_custom() -> void:
	var tool := GameTool.new()
	tool.name = "Tool"
	var menu := GameTool.new()
	menu.name = "Menu"
	_hand.add_child(tool)
	_hand.add_child(menu)
	await _aim_panel()
	tool.ready_now = true
	await _frames(5)
	var ready := [_focus.get_focus(), _focus.get_focus_node() == tool, _pointer.enabled,
		_pickup.enabled, menu.enabled]
	tool.busy_now = true
	await _frames(5)
	var busy := [_focus.get_focus(), _pointer.enabled, _pickup.enabled, _teleport.enabled,
		menu.enabled, tool.enabled]
	tool.busy_now = false
	tool.ready_now = false
	await _frames(5)
	var idle := [_focus.get_focus(), _pointer.enabled, menu.enabled]
	_focus.lock_to(F.CUSTOM)
	await _frames(5)
	var locked := [_focus.get_focus(), _pointer.enabled, _pickup.enabled, tool.enabled,
		menu.enabled]
	_focus.unlock()
	print("custom: ready [focus, is tool, pointer, pickup, menu] %s; busy [focus, pointer, pickup, "
		% [ready] + "teleport, menu, tool] %s; idle [focus, pointer, menu] %s; locked %s"
		% [busy, idle, locked])
	if ready != [F.CUSTOM, true, false, true, true]:
		_failures.append("custom: a ready game function gives %s" % [ready])
	if busy != [F.CUSTOM, false, false, false, false, true]:
		_failures.append("custom: a busy game function gives %s" % [busy])
	if idle != [F.POINTER, true, true]:
		_failures.append("custom: back to idle gives %s" % [idle])
	if locked != [F.CUSTOM, false, false, true, true]:
		_failures.append("custom: locked to CUSTOM gives %s" % [locked])
	tool.queue_free()
	menu.queue_free()
	await _frames(5)


# 7. The fingertip goes before the pickup: a button and a panel next to a grabbable box.
func _test_touch_first() -> void:
	_hide_panel()
	var box := _make_box(TABLE + Vector3(0.08, 0, 0.05))
	var button := GXDKPressButton.new()
	add_child(button)
	button.global_position = BUTTON
	var events: Array[String] = []
	button.pressed.connect(func(_by: Node3D) -> void: events.append("pressed"))
	button.released.connect(func(_by: Node3D) -> void: events.append("released"))
	# Above the button, out of its hover distance: the box is within reach.
	await _move_tip(BUTTON + Vector3(0, 0.08, 0), Vector3.DOWN, Vector3.BACK, 40)
	var near := [_pickup.get_closest_body() == box, _focus.get_focus(), _tip.enabled,
		_pointer.enabled]
	await _move_tip(BUTTON + Vector3(0, 0.02, 0), Vector3.DOWN, Vector3.BACK, 20)
	var over := [_focus.get_focus(), _tip.enabled, _pickup.enabled]
	# The grip points the index (like test_fingertip_touch): it does not grab the box.
	_input[1] = 1.0
	await _move_tip(BUTTON + Vector3(0, 0.02, 0), Vector3.DOWN, Vector3.BACK, 20)
	var grip_over := [_pickup.has_picked_up(), _focus.get_focus()]
	var deepest := 0.0
	for i in 20:
		await _move_tip(BUTTON + Vector3(0, 0.02 - 0.04 * (i + 1) / 20.0, 0), Vector3.DOWN,
			Vector3.BACK, 1)
		deepest = maxf(deepest, button.get_offset())
	var pushing := [_focus.get_focus(), _pickup.enabled, button.get_pusher() == _tip,
		events.duplicate()]
	await _move_tip(BUTTON + Vector3(0, 0.08, 0), Vector3.DOWN, Vector3.BACK, 30)
	# The grip was pressed while the pickup was off: no grab until it is pressed again.
	var away := [_focus.get_focus(), _tip.enabled, _pickup.enabled, events.duplicate(),
		_pickup.has_picked_up()]
	_input[1] = 0.0
	await _frames(10)
	print("touch first: near the box [closest, focus, tip, pointer] %s; over the button [focus, "
		% [near] + "tip, pickup] %s; grip over it [held, focus] %s; pushing [focus, pickup, "
		% [over, grip_over] + "pusher, events] %s (cap %.4f m); away %s" % [pushing, deepest,
		away])
	if near != [true, F.GRAB, true, false]:
		_failures.append("touch first: near the box gives closest %s, focus %s, tip %s, pointer %s"
			% [near[0], _name(near[1]), near[2], near[3]])
	if over != [F.TOUCH, true, false]:
		_failures.append("touch first: over the button gives focus %s, tip %s, pickup %s"
			% [_name(over[0]), over[1], over[2]])
	if grip_over != [false, F.TOUCH]:
		_failures.append("touch first: the grip over the button gives held %s, focus %s"
			% [grip_over[0], _name(grip_over[1])])
	if pushing != [F.TOUCH, false, true, ["pressed"]]:
		_failures.append("touch first: pushing the button gives focus %s, pickup %s, pusher %s, %s"
			% [_name(pushing[0]), pushing[1], pushing[2], pushing[3]])
	if away != [F.GRAB, true, true, ["pressed", "released"], false]:
		_failures.append("touch first: back near the box gives focus %s, tip %s, pickup %s, %s, "
			% [_name(away[0]), away[1], away[2], away[3]] + "held %s" % away[4])
	events.clear()
	# Holding the box: the fingertip is off and the button is not pressed.
	var pose := _grab_pose(box)
	_input[0] = Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.2))
	await _frames(20)
	for i in 20:
		_input[0] = Transform3D(pose.basis, pose.origin + Vector3(0, 0, 0.2 * (1.0 - (i + 1) / 20.0)))
		await _frames(1)
	_input[1] = 1.0
	await _frames(25)
	_input[0] = Transform3D(pose.basis, pose.origin + Vector3(0, 0.1, 0))
	await _frames(15)
	var holding := [_pickup.get_picked_up() == box, _focus.get_focus(), _tip.enabled]
	await _move_tip(BUTTON + Vector3(0, 0.03, 0), Vector3.DOWN, Vector3.BACK, 30)
	await _move_tip(BUTTON + Vector3(0, -0.02, 0), Vector3.DOWN, Vector3.BACK, 20)
	var held_press := [_pickup.has_picked_up(), _tip.enabled, events.duplicate(),
		button.get_offset()]
	await _move_tip(BUTTON + Vector3(0, 0.08, 0), Vector3.DOWN, Vector3.BACK, 20)
	_input[1] = 0.0
	await _frames(10)
	print("touch first: holding [held, focus, tip] %s; pressing while holding [held, tip, events, "
		% [holding] + "cap] %s" % [held_press])
	if holding != [true, F.GRAB, false]:
		_failures.append("touch first: holding the box gives held %s, focus %s, tip %s"
			% [holding[0], _name(holding[1]), holding[2]])
	if held_press.slice(0, 3) != [true, false, []] or held_press[3] > 0.0001:
		_failures.append("touch first: pressing while holding gives held %s, tip %s, %s, cap %.4f m"
			% held_press)
	button.queue_free()
	# A panel next to the box: in front of it the fingertip has the focus.
	box.global_position = TABLE + Vector3(0.08, 0, 0.05)
	box.linear_velocity = Vector3.ZERO
	var panel_at := TABLE + Vector3(-0.1, 0.2, 0.0)
	_panel.global_transform = Transform3D(Basis(), panel_at)
	await _move_tip(panel_at + Vector3(0, 0, 0.1), Vector3.FORWARD, Vector3.DOWN, 40)
	var before := [_pickup.get_closest_body() == box, _focus.get_focus(), _tip.get_touching()]
	await _move_tip(panel_at + Vector3(0, 0, 0.02), Vector3.FORWARD, Vector3.DOWN, 20)
	var front := [_tip.get_touching() != null, _focus.get_focus(), _pickup.enabled]
	await _move_tip(panel_at + Vector3(0, 0, 0.1), Vector3.FORWARD, Vector3.DOWN, 20)
	print("touch first: panel [closest, focus, touching] 10 cm away %s; 2 cm away [touching, "
		% [before] + "focus, pickup] %s" % [front])
	if before != [true, F.GRAB, null]:
		_failures.append("touch first: 10 cm from the panel gives closest %s, focus %s, touching %s"
			% [before[0], _name(before[1]), before[2]])
	if front != [true, F.TOUCH, false]:
		_failures.append("touch first: 2 cm from the panel gives touching %s, focus %s, pickup %s"
			% [front[0], _name(front[1]), front[2]])
	_hide_panel()
	_clicks[0] = 0
	_input[0] = _forward_pose(IDLE)
	box.queue_free()
	await _frames(20)


# 6. The game turns the pointer off and on.
func _test_game_switch() -> void:
	await _aim_panel()
	_pointer.enabled = false
	await _frames(10)
	var off := [_pointer.enabled, _focus.get_focus()]
	_pointer.enabled = true
	await _frames(10)
	var on := [_pointer.enabled, _focus.get_focus(), _pointer.show_laser]
	print("game [pointer, focus(, laser)]: off %s; on %s" % [off, on])
	if off != [false, F.NONE]:
		_failures.append("game: turned off, the pointer is %s with focus %s" % [off[0],
			_name(off[1])])
	if on != [true, F.POINTER, true]:
		_failures.append("game: turned on, the pointer is %s with focus %s, laser %s" % [on[0],
			_name(on[1]), on[2]])
	_focus.queue_free()
	await _frames(5)
	if not _pointer.show_laser or not _pickup.enabled or not _teleport.enabled:
		_failures.append("game: freeing the node does not give the functions back")


func _make_panel() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(300, 300)
	add_child(viewport)
	var button := Button.new()
	button.text = "Point at me"
	button.set_anchors_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(button)
	button.pressed.connect(func() -> void: _clicks[0] += 1)
	_panel = GXDKUI2Din3D.new()
	_panel.display_viewport = viewport
	_panel.display_size = Vector2(0.6, 0.6)
	add_child(_panel)
	_hide_panel()


func _hide_panel() -> void:
	_panel.global_position = Vector3(0, -10, 0)


# Puts the panel 1 m along the pointer's ray, facing it.
func _aim_panel() -> void:
	await _frames(2)
	var dir := -_pointer.global_basis.z.normalized()
	var up := Vector3.UP if absf(dir.y) < 0.9 else Vector3.BACK
	_panel.global_transform = Transform3D(Basis.looking_at(dir, up),
		_pointer.global_position + dir)
	await _frames(10)


func _click_teleport() -> void:
	_input[3] = true
	await _frames(3)
	_input[3] = false
	await _frames(10)


func _make_box(center: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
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
	point.left_hand = false
	point.transform = Transform3D(_palm_forward(), Vector3(0, BOX.y * 0.5, BOX.z * 0.5 + 0.045))
	body.add_child(point)
	add_child(body)
	body.global_position = center
	return body


# The controller pose in front of [param box], palm towards it.
func _grab_pose(box: Node3D) -> Transform3D:
	return Transform3D(_palm_forward(), box.global_position
		+ Vector3(0, BOX.y * 0.5, BOX.z * 0.5 + 0.045))


# Right palm (-X) towards -Z.
func _palm_forward() -> Basis:
	var x := Vector3.BACK
	var y := Vector3.UP
	return Basis(x, y, x.cross(y))


func _forward_pose(at: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(Vector3.FORWARD, Vector3.UP), at)


# Moves the controller so that the index tip goes to [param target], the fingers towards
# [param dir] and the back of the hand (+Y) towards [param up], for [param frames] physics frames.
func _move_tip(target: Vector3, dir: Vector3, up: Vector3, frames: int) -> void:
	var basis := Basis.looking_at(dir, up)
	var hand := _tip.get_xr_collision_hand()
	for i in frames:
		# Tip in the controller's frame: tip in the physical hand's frame (rigid), taken to the
		# tracked hand, which follows the controller without lag.
		var pose: Transform3D = _input[0]
		pose.basis = basis
		var in_hand := hand.global_transform.affine_inverse() * _tip.global_position
		var offset := pose.affine_inverse() * (hand.get_tracked_transform() * in_hand)
		pose.origin = target - basis * offset
		_input[0] = pose
		await _frames(1)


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
	_tracker.set_input(&"trigger", _input[2])
	_tracker.set_input(&"trigger_click", _input[2] > 0.5)
	_tracker.set_input(&"primary_click", _input[3])


## A game function for the hand focus: on or off, busy or ready when the test says.
class GameTool:
	extends Node

	var enabled := true
	var busy_now := false
	var ready_now := false

	func _ready() -> void:
		add_to_group(GXDKHandFocus.CUSTOM_GROUP)

	func _xr_focus_busy() -> bool:
		return busy_now

	func _xr_focus_ready() -> bool:
		return ready_now
