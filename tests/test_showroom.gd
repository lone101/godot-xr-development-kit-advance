#-------------------------------------------------------------------------------
# test_showroom.gd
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

## Headless test of the showroom (fork issue #33), samples/showroom/gxdk_showroom.tscn: it loads
## as a stage without staging and with its own desktop simulator, runs without errors, every
## station is there with its title, help and teleport spot, the player has every function on its
## hands, and each station is wired (a press, a signal or a snap gives what its sign promises).

const Bench := preload("res://tests/gxdk_test_bench.gd")
const SCENE := "res://addons/gxdk_advance/samples/showroom/gxdk_showroom.tscn"
const STATIONS: Array[String] = ["Grab", "Snap", "ButtonsAndUI", "HandFocus", "HandZone",
	"Throw", "Handles", "LongReach", "LookToSelect", "Teleport", "Mantle", "Walking",
	"WorldPull", "GravityWall", "ComfortVignette", "HandInspector", "MixedReality", "PhysicsMonitor",
	"TrackedHands", "Inventory", "AlwaysOnTop", "PullPanel"]
const F := GXDKHandFocus.Function
## A grabbable that moves more than this while the showroom settles was placed badly.
const MAX_SETTLE := 0.1

var _showroom: GXDKStageBase
var _failures: Array[String] = []


func _ready() -> void:
	var packed := load(SCENE) as PackedScene
	if not packed or ResourceLoader.get_resource_uid(SCENE) == -1:
		_failures.append("the scene does not load or has no uid")
		Bench.finish(get_tree(), "showroom", _failures)
		return
	_showroom = packed.instantiate() as GXDKStageBase
	if not _showroom:
		_failures.append("the scene's root is not a GXDKStageBase")
		Bench.finish(get_tree(), "showroom", _failures)
		return
	add_child(_showroom)
	# The simulator has to be active before the player's _ready() looks for the head tracker.
	if not XRServer.get_tracker(&"head"):
		_failures.append("no head tracker when the player is ready")
	var starts := {}
	for body in _grabbables():
		starts[body] = body.global_position
	await _physics(120)
	_check_simulator()
	_check_stations()
	_check_player()
	_check_settled(starts)
	_check_grab()
	await _check_snap()
	await _check_pull_panel()
	_check_buttons_and_ui()
	_check_always_on_top()
	await _check_hand_zone()
	_check_throw()
	await _check_handles()
	_check_long_reach_and_teleport()
	_check_switches()
	await _check_readouts()
	await _check_gravity_wall()
	await _check_inventory()
	Bench.finish(get_tree(), "showroom", _failures)


func _check_simulator() -> void:
	var simulator := _showroom.get_node_or_null("DesktopSimulator") as GXDKDesktopSimulator
	var camera := _showroom.get_node("Player/XROrigin3D/XRCamera3D") as XRCamera3D
	print("simulator: %s, active %s; camera current %s; staged %s" % [simulator != null,
		simulator.is_active() if simulator else false, camera.current, _showroom.is_staged()])
	if not simulator or not simulator.is_active():
		_failures.append("the showroom does not add an active desktop simulator")
	if not camera.current:
		_failures.append("the player's XRCamera3D is not current")
	if _showroom.is_staged():
		_failures.append("is_staged() without staging")


func _check_stations() -> void:
	var stations := _showroom.get_node("Stations")
	var missing: Array[String] = []
	for station_name in STATIONS:
		var s := stations.get_node_or_null(station_name)
		if not s:
			missing.append(station_name)
			continue
		var title := s.get_node_or_null("Title") as Label3D
		var help := s.get_node_or_null("Sign") as Label3D
		if not title or title.text == "" or not help or help.text == "":
			_failures.append("%s: no title or help" % station_name)
		if not s.get_node_or_null("Spot") is GXDKTeleportSpot:
			_failures.append("%s: no teleport spot" % station_name)
	print("stations: %d of %d (%d in the scene); teleport spots %d" % [
		STATIONS.size() - missing.size(), STATIONS.size(), stations.get_child_count(),
		GXDKTeleportSpot.get_spots().size()])
	if not missing.is_empty():
		_failures.append("missing stations: %s" % ", ".join(missing))


func _check_player() -> void:
	var player := _showroom.get_node("Player")
	var expected := {
		"Player": [GXDKWalkMovement, GXDKMantleMovement, GXDKWorldPullMovement, GXDKHeldAction],
		"Player/XROrigin3D": [GXDKRoom, GXDKBodyInventory],
		"Player/XROrigin3D/XRCamera3D": [GXDKComfortVignette, GXDKGazePointer],
		"Player/XROrigin3D/LeftCollisionHand": [GXDKPickup, GXDKPointer, GXDKFingertipTouch,
			GXDKLongReach, GXDKTrackedHandInput, GXDKHandPoseSignals, GXDKWristPanel,
			GXDKInventoryHand, GXDKHandFocus],
		"Player/XROrigin3D/RightCollisionHand": [GXDKPickup, GXDKPointer, GXDKFingertipTouch,
			GXDKLongReach, GXDKTrackedHandInput, GXDKHandPoseSignals, GXDKTeleport,
			GXDKInventoryHand, GXDKHandFocus],
	}
	for path: String in expected:
		var node := _showroom.get_node(path)
		for type: Script in expected[path]:
			if not _child_of_type(node, type):
				_failures.append("%s has no %s" % [path, type.get_global_name()])
	for side: String in ["Left", "Right"]:
		var hand := player.get_node("XROrigin3D/%sCollisionHand" % side)
		var pickup := _child_of_type(hand, GXDKPickup) as GXDKPickup
		if pickup and pickup.collision_mask & GXDKPhysicsLayers.PICKUP_MASK \
				!= GXDKPhysicsLayers.PICKUP_MASK:
			_failures.append("%s pickup mask %d misses grabbables or handles" % [side,
				pickup.collision_mask])
		var focus := _child_of_type(hand, GXDKHandFocus) as GXDKHandFocus
		var functions := [F.GRAB, F.POINTER, F.TOUCH, F.LONG_REACH]
		if side == "Right":
			functions.append(F.TELEPORT)
		for f: int in functions:
			if focus and not focus.get_function_node(f):
				_failures.append("%s hand focus has no %s" % [side, F.keys()[f]])
	var mantle := _child_of_type(player, GXDKMantleMovement) as GXDKMantleMovement
	if mantle and not mantle._get_configuration_warnings().is_empty():
		_failures.append("mantle warnings: %s" % [mantle._get_configuration_warnings()])
	var wrist := _showroom.get_node("%WristPanel") as GXDKWristPanel
	if not _child_of_type(wrist, GXDKUI2Din3D):
		_failures.append("the wrist panel has no GXDKUI2Din3D")
	if (_showroom.get_node("%GazePointer") as GXDKGazePointer).enabled:
		_failures.append("look to select is on at the start")
	if (_showroom.get_node("%WorldPull") as GXDKWorldPullMovement).enabled:
		_failures.append("pulling the world is on at the start")


func _check_settled(starts: Dictionary) -> void:
	var moved: Array[String] = []
	for body: RigidBody3D in starts:
		var shift := body.global_position.distance_to(starts[body])
		if shift > MAX_SETTLE:
			moved.append("%s %.2f m" % [body.name, shift])
	print("settle: %d grabbables, moved: %s" % [starts.size(), moved])
	if not moved.is_empty():
		_failures.append("grabbables moved while settling: %s" % ", ".join(moved))


func _check_grab() -> void:
	var s := _station("Grab")
	for body_name: String in ["Box", "Bottle", "Torch"]:
		var body := s.get_node(body_name)
		var point := _child_of_type(body, GXDKGrabPoint) as GXDKGrabPoint
		if not point or not point.finger_poses:
			_failures.append("%s has no grab point with finger poses" % body_name)
		if not _child_of_type(body, GXDKCues):
			_failures.append("%s has no cues" % body_name)
	var light := _showroom.get_node("%TorchLight") as Light3D
	var held := _showroom.get_node("%HeldAction") as GXDKHeldAction
	held.pressed.emit(null, s.get_node("Torch"))
	var on := light.visible
	held.pressed.emit(null, s.get_node("Box"))
	var other := light.visible
	held.pressed.emit(null, s.get_node("Torch"))
	print("torch: held action on %s, other body %s, off %s" % [on, other, light.visible])
	if not on or not other or light.visible:
		_failures.append("the held action does not switch the torch (on %s, other %s, off %s)"
			% [on, other, not light.visible])


func _check_snap() -> void:
	var s := _station("Snap")
	var charger := s.get_node("ChargerZone") as GXDKSnapZone
	if charger.get_captured_node() != s.get_node("Battery1"):
		_failures.append("the charger does not hold Battery1 at the start (%s)"
			% charger.get_captured_node())
	var lock := _showroom.get_node("%LockZone") as GXDKSnapZone
	var light := _showroom.get_node("%LockLight") as MeshInstance3D
	var blue := s.get_node("BlueKey") as RigidBody3D
	var red := s.get_node("RedKey") as RigidBody3D
	await _drop_at(blue, lock.global_position)
	var blue_held := lock.get_captured_node()
	blue.global_position = s.to_global(Vector3(0.5, 0.82, -0.3))
	await _drop_at(red, lock.global_position)
	var red_held := lock.get_captured_node()
	var color := (light.material_override as StandardMaterial3D).albedo_color
	print("lock: blue key %s, red key %s, light %s" % [blue_held, red_held, color])
	if blue_held:
		_failures.append("the lock takes the blue key")
	if red_held != red:
		_failures.append("the lock does not take the red key (%s)" % red_held)
	var green: Color = (_showroom.get_script() as Script).get_script_constant_map()["ON_COLOR"]
	if not color.is_equal_approx(green):
		_failures.append("the lock light is not green with the key (%s)" % color)


# Pull to release: the panel starts welded in its zone; the button cuts the weld and welds it again.
func _check_pull_panel() -> void:
	var s := _station("PullPanel")
	var zone := _showroom.get_node("%PanelZone") as GXDKSnapZone
	var button := _showroom.get_node("%WeldButton") as GXDKPressButton
	var seam := _showroom.get_node("%WeldSeam") as Node3D
	var label := _showroom.get_node("%PanelLabel") as Label3D
	var start := [zone.get_captured_node() == s.get_node("Panel"), zone.grab_locked, seam.visible,
		label.text]
	button.press()
	await _physics(5)
	var cut := [zone.grab_locked, seam.visible, label.text]
	button.press()
	await _physics(5)
	var welded := [zone.grab_locked, seam.visible]
	print("pull panel: start [captured, locked, seam, label] %s; cut %s; welded again %s" % [start,
		cut, welded])
	if start != [true, true, true, "Welded"]:
		_failures.append("pull panel: at the start [captured, locked, seam, label] %s" % [start])
	if cut != [false, false, "Cut: pull it off"] or welded != [true, true]:
		_failures.append("pull panel: cut %s, welded again %s" % [cut, welded])
	if zone.pull_release_distance <= 0.0 or not zone.keeps_grabbed_body():
		_failures.append("pull panel: the zone does not keep the panel until pulled")
	# The wide panel, for both hands (P52).
	var wide_zone := _showroom.get_node("%WidePanelZone") as GXDKSnapZone
	var wide_label := _showroom.get_node("%WidePanelLabel") as Label3D
	var wide := [wide_zone.get_captured_node() == s.get_node("WidePanel"),
		wide_zone.pull_hands_required, wide_zone.grab_locked, wide_zone.keeps_grabbed_body(),
		wide_label.text]
	wide_zone.pull_needs_more_hands.emit(wide_zone.get_captured_node(), 1, 2)
	var told := wide_label.text
	wide_zone.pull_stopped.emit(wide_zone.get_captured_node())
	print("pull panel: wide [captured, hands, locked, keeps, label] %s, one hand '%s'" % [wide,
		told])
	if wide != [true, 2, false, true, "Pull with both hands"] or told != "1 of 2 hands: use both":
		_failures.append("pull panel: wide [captured, hands, locked, keeps, label] %s, one hand '%s'"
			% [wide, told])


# Body inventory: two slots, three sections, a wrench stored at the hip, a key in the lock.
func _check_inventory() -> void:
	var s := _station("Inventory")
	var body := _showroom.get_node("%BodyInventory") as GXDKBodyInventory
	var inventory := body.get_inventory()
	var slots := body.get_slots().map(func(slot: GXDKBodySlot) -> String: return slot.name)
	var wrench := s.get_node("Wrench1") as RigidBody3D
	var stored := inventory.store(wrench)
	await _physics(2)
	var label := (_showroom.get_node("%InventoryLabel") as Label3D).text
	var lock := _showroom.get_node("%InventoryLock") as GXDKSnapZone
	await _drop_at(s.get_node("Key1") as RigidBody3D, lock.global_position)
	var light := _showroom.get_node("%InventoryLockLight") as MeshInstance3D
	var color := (light.material_override as StandardMaterial3D).albedo_color
	var green: Color = (_showroom.get_script() as Script).get_script_constant_map()["ON_COLOR"]
	print("inventory: slots %s, sections %s, library %d, stored %s, label '%s', lock %s, view %s"
		% [slots, inventory.get_section_ids(), inventory.item_library.size(), stored, label,
		lock.get_captured_node(), body.view != null])
	if slots != ["HipRight", "Back"] or inventory.get_section_ids().size() != 3 \
			or inventory.item_library.size() != 3 or not body.view:
		_failures.append("the body inventory is not two slots, three sections and a view")
	if not stored or inventory.count(inventory.find_item(&"wrench")) != 1:
		_failures.append("the wrench is not stored (%s)" % stored)
	if not label.begins_with("Tools 1 / 4"):
		_failures.append("the inventory label gives '%s'" % label)
	if not color.is_equal_approx(green):
		_failures.append("the inventory lock is not green with a key (%s)" % color)
	# The view button: the 3D tiles and back to the 2D panel (fork issue #62).
	var view_button := _showroom.get_node("%InventoryViewButton") as GXDKPressButton
	view_button.press()
	var is_3d := body.view is GXDKInventoryView3D
	view_button.press()
	var back_2d := body.view != null and not body.view is GXDKInventoryView3D
	print("inventory view: 3D %s, back to 2D %s" % [is_3d, back_2d])
	if not is_3d or not back_2d:
		_failures.append("the view button does not switch the view (3D %s, 2D %s)" % [is_3d,
			back_2d])


func _check_buttons_and_ui() -> void:
	var button := _showroom.get_node("%LampButton") as GXDKPressButton
	var lamp := _showroom.get_node("%Lamp") as Light3D
	button.press()
	var on := lamp.visible
	button.press()
	print("lamp: on %s, off %s" % [on, not lamp.visible])
	if not on or lamp.visible:
		_failures.append("the lamp button does not switch the lamp")
	var field := _showroom.get_node("%NameField") as LineEdit
	field.text_submitted.emit("Ada")
	var greeting := (_showroom.get_node("%Greeting") as Label).text
	if greeting != "Hello, Ada!":
		_failures.append("submitting the name gives '%s'" % greeting)
	var keyboard := _showroom.get_node("%Keyboard") as GXDKVirtualKeyboard3D
	if keyboard.is_open():
		_failures.append("the virtual keyboard is open at the start")
	var focus_button := _showroom.get_node("%FocusButton") as GXDKPressButton
	focus_button.press()
	var focus_text := (_showroom.get_node("%FocusLabel") as Label3D).text
	if focus_text != "Button pressed 1 times":
		_failures.append("the hand focus button gives '%s'" % focus_text)
	if not field.get_viewport().get_parent() is GXDKUI2Din3D:
		_failures.append("the name field is not in a GXDKUI2Din3D's viewport")


# The menu behind the wall: the button draws it and every pointer of the player on top (#79).
func _check_always_on_top() -> void:
	var panel := _showroom.get_node("%OnTopPanel") as GXDKUI2Din3D
	var button := _showroom.get_node("%OnTopButton") as GXDKPressButton
	var pointers: Array[GXDKPointer] = []
	for node in _showroom.get_node("Player").find_children("*", "Node3D", true, false):
		if node is GXDKPointer:
			pointers.append(node)
	var states: Array[bool] = [panel.always_on_top]
	button.press()
	states.append(panel.always_on_top and pointers.all(func(p: GXDKPointer) -> bool:
		return p.laser_on_top))
	button.press()
	states.append(panel.always_on_top or pointers.any(func(p: GXDKPointer) -> bool:
		return p.laser_on_top))
	(_showroom.get_node("%OnTopClick") as Button).pressed.emit()
	var count := (_showroom.get_node("%OnTopCount") as Label).text
	print("always on top [off, on, off]: %s with %d pointers; %s" % [states, pointers.size(), count])
	if states != [false, true, false] or pointers.size() < 4:
		_failures.append("the always on top button gives %s with %d pointers"
			% [states, pointers.size()])
	if count != "Clicked 1 times":
		_failures.append("the menu behind the wall gives '%s'" % count)


func _check_hand_zone() -> void:
	var zone := _showroom.get_node("%HandZone") as GXDKHandZone
	var label := _showroom.get_node("%ZoneLabel") as Label3D
	var hand := Node3D.new()
	hand.add_to_group(GXDKHandZone.HAND_GROUP)
	add_child(hand)
	hand.global_position = zone.global_position
	await _physics(10)
	var entered := label.text
	await _physics(int(zone.hold_time * Engine.physics_ticks_per_second) + 10)
	var held := label.text
	hand.global_position = zone.global_position + Vector3(0, 0.5, 0)
	await _physics(5)
	print("hand zone: '%s', '%s', '%s'" % [entered, held, label.text])
	if entered != "Keep the hand still..." or held != "Held!" \
			or label.text != "Rest a hand on the pad":
		_failures.append("the hand zone gives '%s', '%s', '%s'" % [entered, held, label.text])
	hand.queue_free()


func _check_throw() -> void:
	var s := _station("Throw")
	var targets := get_tree().get_nodes_in_group(&"showroom_throw_target")
	for i in 3:
		var behaviour := _child_of_type(s.get_node("Ball%d" % (i + 1)), GXDKGrabBehaviour) \
			as GXDKGrabBehaviour
		if not behaviour or targets.is_empty() \
				or behaviour.throw_help_group != &"showroom_throw_target":
			_failures.append("Ball%d has no throw help towards a target" % (i + 1))
	var tray := _child_of_type(s.get_node("Tray"), GXDKGrabBehaviour) as GXDKGrabBehaviour
	var puck := _child_of_type(s.get_node("Puck"), GXDKGrabBehaviour) as GXDKGrabBehaviour
	var long_box := _child_of_type(s.get_node("ScalableBox"), GXDKGrabBehaviour) \
		as GXDKGrabBehaviour
	if not tray or tray.lock_rotation != GXDKGrabBehaviour.Axis.X | GXDKGrabBehaviour.Axis.Z:
		_failures.append("the tray does not keep level")
	if not puck or puck.lock_position != GXDKGrabBehaviour.Axis.Y:
		_failures.append("the puck does not slide")
	if not long_box or not long_box.two_hand_scale:
		_failures.append("the long box does not scale with two hands")


func _check_handles() -> void:
	var s := _station("Handles")
	var motions := {"Door": GXDKHandleJoint.Motion.HINGE, "Drawer": GXDKHandleJoint.Motion.SLIDER,
		"Lever": GXDKHandleJoint.Motion.HINGE, "Knob": GXDKHandleJoint.Motion.TWIST}
	for joint_name: String in motions:
		var joint := s.get_node(joint_name) as GXDKHandleJoint
		if not joint or joint.motion != motions[joint_name] \
				or not joint.get_node_or_null("Handle") is GXDKHandle:
			_failures.append("%s is not a %s joint with a handle" % [joint_name,
				GXDKHandleJoint.Motion.keys()[motions[joint_name]]])
	var door := s.get_node("Door") as GXDKHandleJoint
	door.move_to(door.max_value, 0.2)
	await _physics(30)
	var opened := door.value
	door.move_to(door.min_value, 0.2)
	await _physics(30)
	print("door: opened to %.1f, closed to %.1f" % [opened, door.value])
	if absf(opened - 90.0) > 0.5 or absf(door.value) > 0.5:
		_failures.append("the door opens to %.1f and closes to %.1f" % [opened, door.value])
	if (s.get_node("Door/Handle") as GXDKHandle).press_action != "trigger":
		_failures.append("the door does not open with the trigger")


func _check_long_reach_and_teleport() -> void:
	var reach := _station("LongReach")
	var pull := GXDKReachable.get_reachable(reach.get_node("PullBox"))
	var at_range := GXDKReachable.get_reachable(reach.get_node("RangeBox"))
	if not pull or pull.mode != GXDKReachable.Mode.PULL or not at_range \
			or at_range.mode != GXDKReachable.Mode.HOLD_AT_RANGE:
		_failures.append("the long reach boxes are not PULL and HOLD_AT_RANGE")
	var cube := _showroom.get_node("%GazeCube")
	if GXDKGazePointer.get_selectable(cube.get_node("Shape")) != cube:
		_failures.append("the gaze cube is not selectable by looking")
	var area := _station("Teleport").get_node("NoGoArea")
	if not area.is_in_group(&"gxdk_no_teleport"):
		_failures.append("the no-go area is not in gxdk_no_teleport")
	var ledge := _station("Mantle").get_node("Ledge") as StaticBody3D
	if not ledge.collision_layer & GXDKHandle.DEFAULT_LAYER:
		_failures.append("the mantle ledge cannot be grabbed (layer %d)" % ledge.collision_layer)
	var button := _showroom.get_node("%VignetteButton") as Node3D
	if absf(button.global_basis.y.normalized().y) > 0.1:
		_failures.append("the vignette button is not on the wall (up %s)" % button.global_basis.y)


## The press buttons and the wrist menu switch the vignette, the overlay, look to select and
## passthrough.
func _check_switches() -> void:
	var vignette := _showroom.get_node("%Vignette") as GXDKComfortVignette
	var inspector := _showroom.get_node("%Inspector") as GXDKHandInspector
	var gaze := _showroom.get_node("%GazePointer") as GXDKGazePointer
	var states := [vignette.enabled]
	(_showroom.get_node("%VignetteButton") as GXDKPressButton).press()
	states.append(vignette.enabled)
	(_showroom.get_node("%WristVignette") as Button).pressed.emit()
	states.append(vignette.enabled)
	(_showroom.get_node("%InspectorButton") as GXDKPressButton).press()
	states.append(inspector.show_overlay)
	(_showroom.get_node("%WristInspector") as Button).pressed.emit()
	states.append(inspector.show_overlay)
	(_showroom.get_node("%GazeButton") as GXDKPressButton).press()
	states.append(gaze.enabled)
	(_showroom.get_node("%GazeButton") as GXDKPressButton).press()
	states.append(gaze.enabled)
	var pull := _showroom.get_node("%WorldPull") as GXDKWorldPullMovement
	(_showroom.get_node("%WorldPullButton") as GXDKPressButton).press()
	states.append(pull.enabled)
	(_showroom.get_node("%WorldPullButton") as GXDKPressButton).press()
	states.append(pull.enabled)
	print("switches [vignette, off, wrist on, overlay on, wrist off, gaze on, off, pull on, off]: "
		+ "%s" % [states])
	if states != [true, false, true, true, false, true, false, true, false]:
		_failures.append("the switches give %s" % [states])
	var wrist_reset := _showroom.get_node("%WristReset") as Button
	if wrist_reset.pressed.get_connections().is_empty():
		_failures.append("the wrist menu's reset is not wired")
	var on: bool = _showroom.call("toggle_passthrough")
	var label := (_showroom.get_node("%PassthroughLabel") as Label3D).text
	var building := (_showroom.get_node("%Building") as Node3D).visible
	print("passthrough without XR: %s, '%s', building visible %s" % [on, label, building])
	if on or label != "Passthrough: not supported here" or not building:
		_failures.append("passthrough without XR gives %s, '%s', building %s" % [on, label,
			building])


func _check_readouts() -> void:
	var monitor := _showroom.get_node("%PhysicsMonitor") as GXDKPhysicsMonitor
	monitor.update_counts()
	await _physics(2)
	var physics := (_showroom.get_node("%PhysicsLabel") as Label3D).text
	var signals := _showroom.get_node("%LeftPoseSignals") as GXDKHandPoseSignals
	signals.pose_started.emit(&"fist")
	var poses := (_showroom.get_node("%PoseLabel") as Label3D).text
	signals.pose_ended.emit(&"fist")
	var after := (_showroom.get_node("%PoseLabel") as Label3D).text
	print("readouts: '%s'; poses '%s' then '%s'" % [physics.replace("\n", " / "),
		poses.replace("\n", " / "), after.replace("\n", " / ")])
	if not physics.begins_with("Rigid bodies: ") or physics.begins_with("Rigid bodies: 0"):
		_failures.append("the physics monitor readout is '%s'" % physics)
	if poses != "Left: fist\nRight: -" or after != "Left: -\nRight: -":
		_failures.append("the pose readout gives '%s' then '%s'" % [poses, after])


## Last, because it moves the player: in the yellow zone gravity turns it onto the wall (P27).
func _check_gravity_wall() -> void:
	var s := _station("GravityWall")
	var zone := _showroom.get_node("%GravityZone") as Area3D
	var into_wall := -s.global_basis.z
	if zone.gravity_space_override != Area3D.SPACE_OVERRIDE_REPLACE \
			or zone.gravity_direction.normalized().dot(into_wall) < 0.99:
		_failures.append("the gravity zone does not pull towards the wall")
	var player := _showroom.get_node("Player") as CharacterBody3D
	player.global_position = s.to_global(Vector3(0, 0.1, -1.2))
	await _physics(240)
	var wall_face := s.to_global(Vector3(0, 0, -2.4))
	var tilt := rad_to_deg(player.global_basis.y.angle_to(-into_wall))
	var gap := (player.global_position - wall_face).dot(-into_wall)
	print("gravity wall: up %.1f degrees off the wall's normal, %.2f m from its face, " % [tilt,
		gap] + "up_direction %s" % player.up_direction)
	# GXDKRaycastBody rests the body about 0.2 m below the surface it stands on, as on the floor.
	if tilt > 15.0 or gap < -0.3 or gap > 0.3:
		_failures.append("the player does not stand on the gravity wall (%.1f degrees, %.2f m)"
			% [tilt, gap])


#region Helpers
func _station(station_name: String) -> Node3D:
	return _showroom.get_node("Stations/" + station_name) as Node3D


func _grabbables() -> Array[RigidBody3D]:
	var out: Array[RigidBody3D] = []
	for node in _showroom.get_node("Stations").find_children("*", "RigidBody3D", true, false):
		out.append(node as RigidBody3D)
	return out


## Drops a body 2 cm above a point and leaves it a second.
func _drop_at(body: RigidBody3D, point: Vector3) -> void:
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	body.global_position = point + Vector3(0, 0.02, 0)
	await _physics(60)


func _child_of_type(node: Node, type: Variant) -> Node:
	for child in node.get_children():
		if is_instance_of(child, type):
			return child
	return null


func _physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
#endregion
