#-------------------------------------------------------------------------------
# test_fingertip_touch.gd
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

## Headless test of [GXDKFingertipTouch] and [GXDKPressButton] (fork issue #20) with the GXDK
## right hand pointing (grip pressed, trigger loose) and a fake controller:[br]
## 1. The index tip comes down on a button from above: one [signal GXDKPressButton.pressed], the
## cap goes down at least [member GXDKPressButton.press_ratio] of its travel and not past it, the
## stop box keeps the tip from going through; going up gives one
## [signal GXDKPressButton.released] and the cap springs back.[br]
## 2. In [member GXDKPressButton.toggle_mode], two presses switch it on and off.[br]
## 3. A tip that arrives from the side, below the top, does not press it.[br]
## 4. On a [GXDKUI2Din3D] with a [Button] in its viewport, the tip gets the focus in front of the
## panel and touching it and moving back presses the button once.[br]
## 5. [member GXDKHandAttachment.position_offset] moves the tip from the bone, also when set before
## entering the tree.[br]
## 6. With the avatar in [code]IK_ARMS[/code] ([GXDKPlayerAvatar]), the tip follows the avatar's
## index tip ([method GXDKPlayerAvatar.get_fingertip]) and presses a button with it (1 again).
## Usage: [code]res://tests/test_fingertip_touch.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")

## Top of the button.
const BUTTON := Vector3(0.3, 0.9, -0.4)
## Centre of the panel (facing +Z).
const PANEL := Vector3(0.1, 1.2, -0.55)
const IDLE := Vector3(0.25, 1.0, -0.1)
## stop_margin with the avatar: about the radius of its index capsule (1-1.2 cm on the mannequin)
## plus a few millimetres.
const AVATAR_STOP_MARGIN := 0.016

var _tracker: XRControllerTracker
var _origin: Node3D
var _tip: GXDKFingertipTouch
var _pose := Transform3D(Basis(), IDLE)
var _failures: Array[String] = []
var _events: Array = []
# GXDKPressButton.stop_margin of the buttons: the avatar's finger capsules are thicker than the
# GXDK hand's tip, so the stop goes lower for them.
var _stop_margin := 0.01


func _ready() -> void:
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.35, 0.35, 0.38))
	Bench.desktop_camera(self)
	_tracker = Bench.add_controller_tracker(1)
	var player := await _add_player(0)
	await _test_button()
	await _test_toggle()
	await _test_side()
	await _test_ui()
	await _test_offset()
	player.queue_free()
	for i in 5:
		await get_tree().physics_frame
	player = await _add_player(1)
	_stop_margin = AVATAR_STOP_MARGIN
	var before := _failures.size()
	await _test_avatar(player)
	await _test_button()
	for i in range(before, _failures.size()):
		_failures[i] = "avatar " + _failures[i]
	Bench.finish(get_tree(), "fingertip_touch", _failures)


# Player in [param mode] (0 GXDK hands, 1 IK_ARMS) with a fingertip on its right hand.
func _add_player(mode: int) -> Node3D:
	var player := Bench.make_player(mode)
	_tip = GXDKFingertipTouch.new()
	player.get_node("XROrigin3D/RightCollisionHand").add_child(_tip)
	add_child(player)
	_origin = player.get_node("XROrigin3D")
	_pose = Transform3D(Basis(), IDLE)
	await _frames(40)
	return player


# 1. Press and release from above.
func _test_button() -> void:
	var button := _make_button()
	await _move_tip(BUTTON + Vector3(0, 0.03, 0), Vector3.DOWN, 30)
	var deepest := 0.0
	var lowest := INF
	for i in 30:
		await _move_tip(BUTTON + Vector3(0, 0.03 - 0.05 * (i + 1) / 30.0, 0), Vector3.DOWN, 1)
		deepest = maxf(deepest, button.get_offset())
		lowest = minf(lowest, _tip.global_position.y - BUTTON.y)
	await _move_tip(BUTTON + Vector3(0, -0.02, 0), Vector3.DOWN, 10)
	print("button: cap %.4f m down at most (travel %.3f), tip %.4f m from the top at the lowest; %s"
		% [deepest, button.travel, lowest, _events])
	if deepest < button.travel * button.press_ratio or deepest > button.travel + 0.0001:
		_failures.append("button: the cap goes down %.4f m (travel %.3f)" % [deepest, button.travel])
	if lowest < -button.travel - button.stop_margin - 0.006:
		_failures.append("button: the tip goes through the stop (%.4f m)" % lowest)
	if _events != ["pressed"]:
		_failures.append("button: going down gives %s" % [_events])
	_events.clear()
	await _move_tip(BUTTON + Vector3(0, 0.04, 0), Vector3.DOWN, 30)
	print("button: back up, %s, cap %.4f m" % [_events, button.get_offset()])
	if _events != ["released"]:
		_failures.append("button: going up gives %s" % [_events])
	if button.get_offset() > 0.0001 or not is_equal_approx(button.cap.position.y, -0.005):
		_failures.append("button: the cap does not spring back (%.4f m)" % button.get_offset())
	_events.clear()
	button.queue_free()
	await _frames(2)


# 2. Toggle mode.
func _test_toggle() -> void:
	var button := _make_button()
	button.toggle_mode = true
	var states: Array[bool] = []
	button.toggled.connect(func(on: bool) -> void: states.append(on))
	for n in 2:
		await _move_tip(BUTTON + Vector3(0, 0.03, 0), Vector3.DOWN, 20)
		await _move_tip(BUTTON + Vector3(0, -0.02, 0), Vector3.DOWN, 20)
		await _move_tip(BUTTON + Vector3(0, 0.03, 0), Vector3.DOWN, 30)
	print("toggle: %s" % [states])
	if states != [true, false]:
		_failures.append("toggle: two presses give %s" % [states])
	_events.clear()
	button.queue_free()
	await _frames(2)


# 3. From the side, below the top.
func _test_side() -> void:
	var button := _make_button()
	await _move_tip(BUTTON + Vector3(-0.08, 0.04, 0), Vector3.DOWN, 20)
	await _move_tip(BUTTON + Vector3(-0.08, -0.006, 0), Vector3.DOWN, 20)
	for i in 20:
		await _move_tip(BUTTON + Vector3(-0.08 + 0.08 * (i + 1) / 20.0, -0.006, 0), Vector3.DOWN, 1)
	await _frames(10)
	print("side: %s, cap %.4f m" % [_events, button.get_offset()])
	if not _events.is_empty() or button.get_offset() > 0.0001:
		_failures.append("side: arriving from the side gives %s (cap %.4f m)" % [_events,
			button.get_offset()])
	_events.clear()
	await _move_tip(BUTTON + Vector3(-0.08, 0.04, 0), Vector3.DOWN, 20)
	button.queue_free()
	await _frames(2)


# 4. A Button in a GXDKUI2Din3D.
func _test_ui() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(300, 200)
	add_child(viewport)
	var ui_button := Button.new()
	ui_button.text = "Touch me"
	ui_button.set_anchors_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(ui_button)
	var clicks := [0]
	ui_button.pressed.connect(func() -> void: clicks[0] += 1)
	var panel := GXDKUI2Din3D.new()
	panel.display_viewport = viewport
	panel.display_size = Vector2(0.3, 0.2)
	add_child(panel)
	panel.global_position = PANEL
	await _move_tip(PANEL + Vector3(0, 0, 0.1), Vector3.FORWARD, 30)
	var far := _tip.get_touching()
	await _move_tip(PANEL + Vector3(0, 0, 0.02), Vector3.FORWARD, 20)
	var hover := _tip.get_touching() != null and not _tip.is_touch_pressed()
	await _move_tip(PANEL + Vector3(0, 0, -0.01), Vector3.FORWARD, 20)
	var touching := _tip.is_touch_pressed()
	await _move_tip(PANEL + Vector3(0, 0, 0.1), Vector3.FORWARD, 30)
	print("ui: focus far %s, hover %s, pressed touching %s, %d clicks" % [far != null, hover,
		touching, clicks[0]])
	if far != null:
		_failures.append("ui: the tip has focus 10 cm away")
	if not hover:
		_failures.append("ui: the tip has no focus 2 cm in front of the panel, or presses already")
	if not touching:
		_failures.append("ui: touching the panel does not press")
	if clicks[0] != 1:
		_failures.append("ui: the Button is pressed %d times (expected 1)" % clicks[0])
	if _tip.get_touching() != null:
		_failures.append("ui: the tip keeps the focus after moving away")


# 5. position_offset is respected, in the tip bone's space.
func _test_offset() -> void:
	var hand := _tip.get_xr_collision_hand()
	var offset := Vector3(0.0, 0.012, 0.0)
	_tip.position_offset = offset
	await _frames(3)
	var expected := hand.global_transform * hand.get_bone_transform("RightIndexTip") * offset
	var error := _tip.global_position.distance_to(expected)
	# One set before entering the tree keeps it (GXDKPointer puts its own when entering).
	var other := GXDKFingertipTouch.new()
	other.position_offset = offset
	hand.add_child(other)
	var kept := other.position_offset
	other.queue_free()
	_tip.position_offset = Vector3.ZERO
	await _frames(3)
	print("offset: tip %.4f m from the bone + offset; set before entering: %s" % [error, kept])
	if error > 0.001:
		_failures.append("offset: position_offset does not move the tip (%.4f m)" % error)
	if not kept.is_equal_approx(offset):
		_failures.append("offset: a position_offset set before entering the tree is lost (%s)"
			% kept)


# 6. With the avatar: the tip is the avatar's index tip, not the GXDK bone.
func _test_avatar(player: Node3D) -> void:
	var avatar := player.get_node("XROrigin3D/GXDKPlayerAvatar") as GXDKPlayerAvatar
	var hand := _tip.get_xr_collision_hand()
	await _move_tip(BUTTON + Vector3(0, 0.08, 0), Vector3.DOWN, 20)
	if _tip.get_followed_avatar() != avatar:
		_failures.append("the tip does not follow the avatar")
		return
	# Read in skeleton_updated, after the IK and after the tip has been placed.
	var gaps := [INF, 0.0]
	var read := func() -> void:
		var t: Variant = avatar.get_fingertip(1, 1)
		if t is Transform3D:
			gaps[0] = _tip.global_position.distance_to((t as Transform3D).origin)
		gaps[1] = _tip.global_position.distance_to(
			hand.global_transform * hand.get_bone_transform("RightIndexTip").origin)
	avatar.get_skeleton().skeleton_updated.connect(read)
	await _frames(3)
	avatar.get_skeleton().skeleton_updated.disconnect(read)
	print("avatar: tip %.4f m from the avatar's index tip, %.4f m from the GXDK bone" % gaps)
	if gaps[0] > 0.001:
		_failures.append("the tip is %.4f m from the avatar's index tip" % gaps[0])


func _make_button() -> GXDKPressButton:
	var button := GXDKPressButton.new()
	var cap := Bench.box_mesh(Vector3(0.04, 0.01, 0.04), Color(0.8, 0.2, 0.2))
	cap.name = "Cap"
	cap.position = Vector3(0, -0.005, 0)
	button.add_child(cap)
	button.cap = cap
	button.stop_margin = _stop_margin
	add_child(button)
	button.global_position = BUTTON
	button.pressed.connect(func(_by: Node3D) -> void: _events.append("pressed"))
	button.released.connect(func(_by: Node3D) -> void: _events.append("released"))
	return button


# Moves the controller so that the index tip goes to [param target], with the fingers pointing
# towards [param dir], for [param frames] physics frames.
func _move_tip(target: Vector3, dir: Vector3, frames: int) -> void:
	var basis := Basis.looking_at(dir, Vector3.BACK if absf(dir.y) > 0.9 else Vector3.UP)
	_pose.basis = basis
	var hand := _tip.get_xr_collision_hand()
	for i in frames:
		# Tip in the controller's frame: tip in the physical hand's frame (rigid), taken to the
		# tracked hand, which follows the controller without lag.
		var in_hand := hand.global_transform.affine_inverse() * _tip.global_position
		var offset := _pose.affine_inverse() * (hand.get_tracked_transform() * in_hand)
		_pose.origin = target - basis * offset
		await _frames(1)


func _frames(frames: int) -> void:
	await Bench.physics_frames(get_tree(), frames, _apply_input)


# Keeps the simulated controllers' poses and inputs.
func _apply_input() -> void:
	Bench.set_grip_pose(_tracker, _origin, _pose)
	_tracker.set_input(&"grip", 1.0)
	_tracker.set_input(&"grip_click", true)
	_tracker.set_input(&"trigger", 0.0)
