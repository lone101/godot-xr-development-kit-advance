#-------------------------------------------------------------------------------
# test_desktop_simulator.gd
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

## Headless test of [GXDKDesktopSimulator] with the GXDK player
## ([code]prefabs/gxdk_character_body_3d.tscn[/code], without avatar): that it activates by itself
## without XR, that the [XRCamera3D] is current and follows the head tracker, that the mouse moves
## the active controller and the left click gives the trigger, that the right controller grabs a
## box from a table with [kbd]G[/kbd], lifts it and drops it, that [kbd]S[/kbd] walks backwards with
## [GXDKDirectMovement], that [member GXDKDesktopSimulator.action_aliases] publishes the inputs
## under a game's own action names, that [kbd]B[/kbd] takes the hand to the body slots of a
## [GXDKBodyInventory] (with [kbd]G[/kbd], the whole inventory gesture from the keyboard) and,
## with two items in the slot and a [GXDKInventoryView3D] as the view, opens the 3D view, that
## [kbd]Q[/kbd] held tilts the head (roll) and [kbd]X[/kbd] levels it, and that [kbd]F2[/kbd]
## switches to the free camera and back.
## The keys and the mouse are sent with [method Input.parse_input_event], as if they were pressed.
## With a folder (and without [code]--headless[/code]) it saves a screenshot with the simulator.
## Usage: [code]res://tests/test_desktop_simulator.tscn -- [folder][/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const PLAYER_SCENE := "res://addons/gxdk_advance/prefabs/gxdk_character_body_3d.tscn"
## Centre of the table's top face (in front of the player).
const TABLE := Vector3(0.15, 0.75, -0.55)
const BOX_SIZE := 0.08
## The least the box has to rise when the hand rises 25 cm.
const MIN_LIFT := 0.15
## The least the player has to move back with S in one second.
const MIN_WALK := 0.3
const INVENTORY_SCENE := "res://addons/gxdk_advance/components/inventory/gxdk_body_inventory.tscn"

var _sim: GXDKDesktopSimulator
var _player: CharacterBody3D
var _box: RigidBody3D
var _failures: Array[String] = []


func _ready() -> void:
	var folder := Bench.arg_str(0, "")
	Bench.add_environment(self)
	Bench.add_box(self, Vector3(0, -0.05, 0), Vector3(6, 0.1, 6), Color(0.35, 0.35, 0.38))
	Bench.add_box(self, TABLE - Vector3(0, 0.375, 0), Vector3(0.6, 0.75, 0.4),
		Color(0.55, 0.42, 0.3))
	_box = _make_box()
	add_child(_box)
	_box.global_position = TABLE + Vector3(0, BOX_SIZE * 0.5, 0)
	# Before the player, like an autoload: that way the player finds the head tracker.
	_sim = GXDKDesktopSimulator.new()
	add_child(_sim)
	if not _sim.is_active():
		_failures.append("it does not activate on entering the tree without XR (activation = AUTO)")
		Bench.finish(get_tree(), "desktop_simulator", _failures)
		return
	_player = (load(PLAYER_SCENE) as PackedScene).instantiate() as CharacterBody3D
	# GXDKPickup on the right hand and GXDKDirectMovement on the left, as a game would set it up.
	var pickup := GXDKPickup.new()
	pickup.name = "GXDKPickup"
	pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK
	_player.get_node("XROrigin3D/RightCollisionHand").add_child(pickup)
	var walk := GXDKDirectMovement.new()
	walk.name = "GXDKDirectMovement"
	_player.get_node("XROrigin3D/LeftCollisionHand").add_child(walk)
	# The body inventory and the right hand's gesture, for B (body slots).
	var inv_hand := GXDKInventoryHand.new()
	inv_hand.name = "GXDKInventoryHand"
	_player.get_node("XROrigin3D/RightCollisionHand").add_child(inv_hand)
	_player.get_node("XROrigin3D").add_child((load(INVENTORY_SCENE) as PackedScene).instantiate())
	add_child(_player)

	await _check_activation()
	await _check_mouse()
	await _check_grab()
	await _check_walk()
	await _check_aliases()
	await _check_body_slots()
	await _check_body_view_3d()
	await _check_head_roll()
	await _check_linked_hands()
	await _check_free_camera()
	if folder != "" and Bench.can_capture():
		_sim.look_at_point(TABLE)
		await Bench.process_frames(get_tree(), 10)
		var path := await _sim.capture_screenshot(folder.path_join("desktop_simulator.png"))
		print("screenshot: ", path)
		if path == "":
			_failures.append("the screenshot was not saved")
	Bench.finish(get_tree(), "desktop_simulator", _failures)


## Grabbable box with [GXDKGrabPoint], on layers 1 and 2 (as in [code]test_finger_grab[/code]).
func _make_box() -> RigidBody3D:
	var body := RigidBody3D.new()
	body.name = "Box"
	body.collision_layer = 3
	body.collision_mask = 3
	body.mass = 0.3
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3.ONE * BOX_SIZE
	cs.shape = shape
	body.add_child(cs)
	body.add_child(Bench.box_mesh(shape.size, Color(0.3, 0.5, 0.8)))
	var grab := GXDKGrabPoint.new()
	grab.name = "GrabPoint"
	body.add_child(grab)
	body.add_child(GXDKRigidBodyBehaviour.new())
	return body


func _check_activation() -> void:
	await Bench.process_frames(get_tree(), 5)
	var head := XRServer.get_tracker(&"head") as XRPositionalTracker
	if head == null or head.get_pose(&"default") == null:
		_failures.append("there is no head tracker with a pose")
	var cam := _sim.get_xr_camera()
	if cam == null or not cam.current:
		_failures.append("the player's XRCamera3D is not the current one")
	elif absf(cam.position.y - _sim.head_height) > 0.01:
		_failures.append("the XRCamera3D is at %.2f m, not at %.2f" % [cam.position.y,
			_sim.head_height])
	print("active; camera %.2f m above the origin" % (cam.position.y if cam else -1.0))


func _check_mouse() -> void:
	var size := get_viewport().get_visible_rect().size
	if size.x < 1.0 or size.y < 1.0:
		print("window without size: the mouse is skipped")
		return
	var motion := InputEventMouseMotion.new()
	motion.position = size * 0.5
	Input.parse_input_event(motion)
	await Bench.process_frames(get_tree(), 3)
	var local := _sim.get_hand_transform(GXDKDesktopSimulator.RIGHT).origin
	var expected := Vector3(0, 0, -_sim.hand_distance_default)
	print("right hand with the cursor in the centre: %s" % local)
	if local.distance_to(expected) > 0.01:
		_failures.append("the mouse does not take the hand to the centre (%s)" % local)
	var tracker := XRServer.get_tracker(&"right_hand") as XRControllerTracker
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = motion.position
	click.pressed = true
	Input.parse_input_event(click)
	await Bench.process_frames(get_tree(), 3)
	if float(tracker.get_input(&"trigger")) < 1.0:
		_failures.append("the left click does not press the trigger")
	click = click.duplicate()
	click.pressed = false
	Input.parse_input_event(click)
	await Bench.process_frames(get_tree(), 3)
	if float(tracker.get_input(&"trigger")) > 0.0:
		_failures.append("the trigger is not released")


func _check_grab() -> void:
	var top := _box.global_position + Vector3(0, BOX_SIZE * 0.5, 0)
	# Hand above the box, with the palm (its -X) downwards; goes down slowly from 20 cm.
	var palm_down := Basis(Vector3.UP, Vector3.BACK.cross(Vector3.UP), Vector3.BACK)
	var near := Transform3D(palm_down, top + Vector3(0, 0.06, 0))
	var far := Transform3D(palm_down, near.origin + Vector3(0, 0.2, 0))
	_sim.set_hand_global_transform(GXDKDesktopSimulator.RIGHT, far)
	await _physics(20)
	for i in 20:
		_sim.set_hand_global_transform(GXDKDesktopSimulator.RIGHT,
			far.interpolate_with(near, (i + 1) / 20.0))
		await _physics(1)
	await _physics(10)
	_press_key(KEY_G)
	await _physics(25)
	var by := GXDKPickup.picked_up_by(_box)
	print("grabbed with G: %s" % (by != null))
	if by == null:
		_failures.append("the box is not grabbed with G")
		return
	var y0 := _box.global_position.y
	_sim.set_hand_global_transform(GXDKDesktopSimulator.RIGHT,
		Transform3D(palm_down, near.origin + Vector3(0, 0.25, 0)))
	await _physics(30)
	var lift := _box.global_position.y - y0
	print("the box rises %.3f m (the hand 0.25 m)" % lift)
	if lift < MIN_LIFT:
		_failures.append("the box does not follow the hand (%.3f m)" % lift)
	_press_key(KEY_G)
	await _physics(10)
	if GXDKPickup.picked_up_by(_box) != null:
		_failures.append("the box is not released with G")
	_sim.reset_hands()
	await _physics(60)


func _check_walk() -> void:
	var z0 := _player.global_position.z
	_hold_key(KEY_S, true)
	await _physics(60)
	_hold_key(KEY_S, false)
	await _physics(20)
	var walked := _player.global_position.z - z0
	print("with S the player moves back %.2f m" % walked)
	if walked < MIN_WALK:
		_failures.append("S does not move the player back (%.2f m)" % walked)


func _check_aliases() -> void:
	_sim.action_aliases = {&"move": &"primary", &"grab": &"grip"}
	var left := XRServer.get_tracker(&"left_hand") as XRControllerTracker
	var right := XRServer.get_tracker(&"right_hand") as XRControllerTracker
	_hold_key(KEY_W, true)
	_sim.set_grip_locked(GXDKDesktopSimulator.RIGHT, true)
	await Bench.process_frames(get_tree(), 3)
	var move: Variant = left.get_input(&"move")
	var grab: Variant = right.get_input(&"grab")
	print("aliases: move %s, grab %s" % [move, grab])
	if not move is Vector2 or (move as Vector2).y < 0.99:
		_failures.append("the alias move does not carry the left stick (%s)" % [move])
	if float(grab) < 1.0:
		_failures.append("the alias grab does not carry the grip (%s)" % [grab])
	_hold_key(KEY_W, false)
	_sim.set_grip_locked(GXDKDesktopSimulator.RIGHT, false)
	await Bench.process_frames(get_tree(), 3)
	if (left.get_input(&"move") as Vector2) != Vector2.ZERO or float(right.get_input(&"grab")) > 0.0:
		_failures.append("the aliases do not go back to rest")
	_sim.action_aliases = {}
	await _physics(10)


# B: the right hand to the left hip (one item), G grips, B again pulls it out to the right hip.
func _check_body_slots() -> void:
	var body := GXDKBodyInventory.get_for(_player.get_node("XROrigin3D/RightCollisionHand"))
	var hand: GXDKInventoryHand = _player.get_node("XROrigin3D/RightCollisionHand").get_node(
		"GXDKInventoryHand")
	var item := GXDKItemDefinition.new()
	item.id = &"cube"
	item.scene = _cube_scene(item)
	body.get_inventory().add(item, 1, &"left_hip")
	_sim.active_hand = GXDKDesktopSimulator.RIGHT
	_press_key(KEY_B)
	await _physics(10)
	var slot := body.get_slot_of(hand.get_hand())
	var at_hip := [slot.name if slot else &"", hand.get_state()]
	_press_key(KEY_G)
	await _physics(5)
	var gripping := hand.get_state()
	_press_key(KEY_B)
	await _physics(15)
	var held := GXDKPickup.get_pickup(hand.get_hand()).get_picked_up()
	var taken := [held != null, body.get_inventory().count(item)]
	_press_key(KEY_G)
	_press_key(KEY_R)
	await _physics(10)
	print("body slots: B -> [slot, state] %s; G -> %s; B -> [held, left] %s" % [at_hip, gripping,
		taken])
	if at_hip != [&"HipLeft", GXDKInventoryHand.State.HOVER]:
		_failures.append("B does not take the hand to the left hip slot: %s" % [at_hip])
	if gripping != GXDKInventoryHand.State.PULL:
		_failures.append("G in the slot does not start the pull: %s" % gripping)
	if taken != [true, 0]:
		_failures.append("B to the next slot does not pull the item out: %s" % [taken])
	if is_instance_valid(held):
		held.queue_free()


# B and G with two items in the slot and the 3D view (fork issue #62): the view opens.
func _check_body_view_3d() -> void:
	var body := GXDKBodyInventory.get_for(_player.get_node("XROrigin3D/RightCollisionHand"))
	var hand: GXDKInventoryHand = _player.get_node("XROrigin3D/RightCollisionHand").get_node(
		"GXDKInventoryHand")
	var view := (load("res://addons/gxdk_advance/components/inventory/gxdk_inventory_view_3d.tscn")
		as PackedScene).instantiate() as GXDKInventoryView3D
	body.add_child(view)
	var view_2d := body.view
	body.view = view
	var item := GXDKItemDefinition.new()
	item.id = &"cube3d"
	item.scene = _cube_scene(item)
	body.get_inventory().clear()
	body.get_inventory().add(item, 2, &"left_hip")
	_sim.active_hand = GXDKDesktopSimulator.RIGHT
	# B goes on from the slot the last check left; up to the left hip.
	for i in 5:
		_press_key(KEY_B)
		await _physics(10)
		var slot := body.get_slot_of(hand.get_hand())
		if slot and slot.name == &"HipLeft":
			break
	_press_key(KEY_G)
	await _physics(5)
	_press_key(KEY_B)
	await _physics(15)
	var opened := [view.is_open(), hand.get_state(), view.get_tiles().size()]
	_press_key(KEY_G)
	_press_key(KEY_R)
	await _physics(10)
	var closed := view.is_open()
	print("body view 3D: B, G, B -> [open, state, tiles] %s; G -> open %s" % [opened, closed])
	if opened != [true, GXDKInventoryHand.State.VIEW, 2]:
		_failures.append("B and G do not open the 3D view: %s" % [opened])
	if closed:
		_failures.append("letting go with G does not close the 3D view")
	body.get_inventory().clear()
	body.view = view_2d
	view.queue_free()


func _cube_scene(item: GXDKItemDefinition) -> PackedScene:
	var cube := RigidBody3D.new()
	cube.collision_layer = GXDKPhysicsLayers.PICKABLE
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3.ONE * 0.05
	cs.shape = shape
	cube.add_child(cs)
	cs.owner = cube
	var node := GXDKInventoryItem.new()
	node.item = item
	cube.add_child(node)
	node.owner = cube
	var packed := PackedScene.new()
	packed.pack(cube)
	cube.free()
	return packed


# Q held half a second tilts the head about 45° to the left; X levels it; head_roll by code too.
func _check_head_roll() -> void:
	_hold_key(KEY_Q, true)
	await Bench.process_frames(get_tree(), 30)
	_hold_key(KEY_Q, false)
	await Bench.process_frames(get_tree(), 2)
	var cam := _sim.get_xr_camera()
	var up := _sim.get_origin().global_basis.y
	var held := [_sim.head_roll, cam.global_basis.x.dot(up)]
	_press_key(KEY_X)
	await Bench.process_frames(get_tree(), 2)
	var level := [_sim.head_roll, cam.global_basis.x.dot(up)]
	_sim.head_roll = -90.0
	await Bench.process_frames(get_tree(), 2)
	var by_code := [_sim.head_roll, cam.global_basis.x.dot(up)]
	_sim.head_roll = 0.0
	print("head roll: Q held %s, X %s, head_roll = -90 %s" % [held, level, by_code])
	if held[0] < 30.0 or held[0] > 60.0 or held[1] < 0.5:
		_failures.append("Q held 0.5 s tilts the head %.1f° (camera X on up %.2f)" % held)
	if absf(level[0]) > 0.01 or absf(level[1]) > 0.01:
		_failures.append("X leaves the head at %.1f° (camera X on up %.2f)" % level)
	if absf(by_code[0] + 90.0) > 0.01 or by_code[1] > -0.99:
		_failures.append("head_roll = -90 gives %.1f° (camera X on up %.2f)" % by_code)


# L links the hands: the wheel brings the active hand closer and the other one moves as much (a
# pull with both hands, P52); L again unlinks them.
func _check_linked_hands() -> void:
	_sim.reset_hands()
	_press_key(KEY_L)
	await Bench.process_frames(get_tree(), 2)
	var linked := _sim.linked_hands
	var before: Array[Vector3] = [_sim.get_hand_transform(GXDKDesktopSimulator.LEFT).origin,
		_sim.get_hand_transform(GXDKDesktopSimulator.RIGHT).origin]
	for i in 3:
		_wheel(MOUSE_BUTTON_WHEEL_DOWN)
	await Bench.process_frames(get_tree(), 2)
	var left_moved := _sim.get_hand_transform(GXDKDesktopSimulator.LEFT).origin - before[0]
	var right_moved := _sim.get_hand_transform(GXDKDesktopSimulator.RIGHT).origin - before[1]
	_press_key(KEY_L)
	await Bench.process_frames(get_tree(), 2)
	var left_at := _sim.get_hand_transform(GXDKDesktopSimulator.LEFT).origin
	_wheel(MOUSE_BUTTON_WHEEL_UP)
	await Bench.process_frames(get_tree(), 2)
	var unlinked_moved := _sim.get_hand_transform(GXDKDesktopSimulator.LEFT).origin \
		.distance_to(left_at)
	print("linked hands: L %s, three wheel steps move the right hand %s and the left %s; unlinked "
		% [linked, right_moved, left_moved] + "the left hand moves %.4f m" % unlinked_moved)
	if not linked or right_moved.length() < 0.05 or left_moved.distance_to(right_moved) > 0.001:
		_failures.append("L does not move both hands together (right %s, left %s)" % [right_moved,
			left_moved])
	if _sim.linked_hands or unlinked_moved > 0.0001:
		_failures.append("L again does not unlink the hands (the left one moved %.4f m)"
			% unlinked_moved)
	_sim.reset_hands()


func _wheel(button: MouseButton) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = true
	Input.parse_input_event(e)


func _check_free_camera() -> void:
	_press_key(KEY_F2)
	await Bench.process_frames(get_tree(), 3)
	var free_cam := _sim.get_free_camera()
	if _sim.view != GXDKDesktopSimulator.View.FREE or not free_cam.current:
		_failures.append("F2 does not switch to the free camera")
	_press_key(KEY_F2)
	await Bench.process_frames(get_tree(), 3)
	if _sim.view != GXDKDesktopSimulator.View.PLAYER or not _sim.get_xr_camera().current:
		_failures.append("F2 does not go back to the player's view")


func _press_key(key: Key) -> void:
	_hold_key(key, true)
	_hold_key(key, false)


func _hold_key(key: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = key
	e.physical_keycode = key
	e.pressed = pressed
	Input.parse_input_event(e)


func _physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
