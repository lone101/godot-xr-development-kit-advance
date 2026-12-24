#-------------------------------------------------------------------------------
# build_showroom.gd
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

extends SceneTree

## Builds samples/showroom/gxdk_showroom.tscn (fork issue #33): every station of the showroom,
## made of primitives, with the kit's real nodes, saved as a scene that can be opened and edited in
## the editor. A tool, not a test (it does not start with test_). Run it on the host project that
## check.py leaves set up and copy the scene back to the repository:
##
##   godot --headless --path <output>/host --script res://tests/showroom/build_showroom.gd
##   copy <output>/host/addons/gxdk_advance/samples/showroom/gxdk_showroom.tscn
##        samples/showroom/
##
## The scene keeps its uid between runs. The grab points are solved with GXDKFingerPoseSolver, so
## the finger poses come from the kit's hand closing on each object. This tool lives in a folder of
## its own because check.py's load_all.gd loads the files of tests/ before its folders, and loading
## it first loads the kit's classes in an order that leaks a script cycle at exit.

const KIT := "res://addons/gxdk_advance/"
const OUTPUT := KIT + "samples/showroom/gxdk_showroom.tscn"
const SHOWROOM_SCRIPT := KIT + "samples/showroom/gxdk_showroom.gd"
const PLAYER_SCENE := KIT + "body/gxdk_avatar_character_body_3d.tscn"
const ENVIRONMENT := KIT + "staging/base_stages/gxdk_default_environment.tres"
const INVENTORY := KIT + "samples/showroom/inventory/"
const INVENTORY_VIEW := KIT + "components/inventory/gxdk_inventory_view.tscn"
const INVENTORY_VIEW_3D := KIT + "components/inventory/gxdk_inventory_view_3d.tscn"
const Items := preload("build_showroom_items.gd")

const GRABBABLE_LAYERS := GXDKPhysicsLayers.WORLD | GXDKPhysicsLayers.PICKABLE
const TABLE_TOP := 0.8
const WALL_BUTTON := Basis(Vector3.RIGHT, PI * 0.5)

const FLOOR_COLOR := Color(0.42, 0.43, 0.46)
const WALL_COLOR := Color(0.62, 0.6, 0.56)
const TABLE_COLOR := Color(0.55, 0.42, 0.3)
const METAL_COLOR := Color(0.3, 0.3, 0.32)
const BUTTON_COLOR := Color(0.85, 0.2, 0.2)
const OFF_COLOR := Color(0.35, 0.35, 0.38)

var _root: Node3D
var _stations: Node3D
var _highlight: StandardMaterial3D
var _unique: Array[Node] = []
# Item definitions of the inventory station, by id (saved to INVENTORY first).
var _items := {}


func _initialize() -> void:
	_build.call_deferred()


func _build() -> void:
	_root = Node3D.new()
	_root.name = "Showroom"
	_root.set_script(load(SHOWROOM_SCRIPT))
	_highlight = StandardMaterial3D.new()
	_highlight.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_highlight.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_highlight.albedo_color = Color(1.0, 0.85, 0.3, 0.25)
	_highlight.cull_mode = BaseMaterial3D.CULL_FRONT
	_highlight.grow = true
	_highlight.grow_amount = 0.006

	if _build_inventory_items() != OK:
		quit(1)
		return
	_build_environment()
	_build_player()
	_stations = _add(_root, Node3D.new(), "Stations")
	var welcome := _label(_root, "Welcome", "GXDK ADVANCE SHOWROOM", Vector3(0, 3.0, -4.6), 96)
	welcome.pixel_size = 0.003
	_label(_root, "Help", "Each station has a teleport spot in front of it.\n"
		+ "Left stick walks, right stick turns; click the right stick to teleport.\n"
		+ "Look at your left palm for the wrist menu.", Vector3(0, 2.55, -4.6), 40)

	await _build_grab()
	await _build_snap()
	_build_buttons_and_ui()
	_build_hand_focus()
	_build_hand_zone()
	_build_throw()
	_build_handles()
	_build_long_reach()
	_build_look_to_select()
	_build_teleport()
	_build_mantle()
	_build_walking()
	_build_world_pull()
	_build_gravity_wall()
	Items.pull_panel(self)
	_build_control_wall()
	_build_inventory()
	_build_always_on_top()

	_own(_root)
	# The functions are added inside the player's hands and camera: its children must be editable.
	_root.set_editable_instance(_root.get_node("Player"), true)
	for node in _unique:
		node.unique_name_in_owner = true
	var packed := PackedScene.new()
	var error := packed.pack(_root)
	if error != OK:
		push_error("build_showroom: pack failed (%s)" % error_string(error))
		quit(1)
		return
	var uid := ResourceLoader.get_resource_uid(OUTPUT) if FileAccess.file_exists(OUTPUT) else -1
	if uid == -1:
		uid = ResourceUID.create_id()
	error = ResourceSaver.save(packed, OUTPUT)
	if error == OK:
		error = _write_uids(OUTPUT, uid)
	if error != OK:
		push_error("build_showroom: save failed (%s)" % error_string(error))
		quit(1)
		return
	print("SAVED %s with %d stations" % [OUTPUT, _stations.get_child_count()])
	_root.free()
	quit(0)


## Run with --script, the saver writes no uid: the scene keeps [param uid] and each external
## resource gets its own, as the editor would write them.
func _write_uids(path: String, uid: int) -> Error:
	var lines := FileAccess.get_file_as_string(path).split("\n")
	var path_regex := RegEx.create_from_string('path="([^"]+)"')
	for i in lines.size():
		var line := lines[i]
		if (line.begins_with("[gd_scene") or line.begins_with("[gd_resource")) \
				and not line.contains(" uid="):
			lines[i] = line.trim_suffix("]") + " uid=\"%s\"]" % ResourceUID.id_to_text(uid)
		elif line.begins_with("[ext_resource") and not line.contains(" uid="):
			var found := path_regex.search(line)
			var ext_uid := ResourceLoader.get_resource_uid(found.get_string(1)) if found else -1
			if ext_uid == -1:
				push_error("build_showroom: no uid for %s" % line)
				return ERR_FILE_NOT_FOUND
			lines[i] = line.replace(" path=", " uid=\"%s\" path=" % ResourceUID.id_to_text(ext_uid))
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not file:
		return FileAccess.get_open_error()
	file.store_string("\n".join(lines))
	return OK


#region Room and player
func _build_environment() -> void:
	var environment := _add(_root, WorldEnvironment.new(), "WorldEnvironment") as WorldEnvironment
	environment.environment = load(ENVIRONMENT)
	var sun := _add(_root, DirectionalLight3D.new(), "Sun") as DirectionalLight3D
	sun.rotation_degrees = Vector3(-55, 35, 0)
	sun.shadow_enabled = true
	var building := _unique_node(_add(_root, Node3D.new(), "Building"))
	_static_box(building, "Floor", Vector3(0, -0.05, 0), Vector3(20, 0.1, 20), FLOOR_COLOR)
	for i in 4:
		var side := Vector3.FORWARD.rotated(Vector3.UP, i * PI * 0.5)
		var wall := _static_box(building, "Wall%d" % (i + 1), side * 10.1 + Vector3(0, 0.5, 0),
			Vector3(20.4, 1.0, 0.2), WALL_COLOR)
		wall.rotation.y = i * PI * 0.5


## The avatar prefab (GXDK hands until it gets a model), with every function on both hands.
func _build_player() -> void:
	var player := (load(PLAYER_SCENE) as PackedScene).instantiate(
		PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
	player.name = "Player"
	_root.add_child(player)
	_unique_node(player)
	_add(player, GXDKWalkMovement.new(), "GXDKWalkMovement")
	_add(player, GXDKMantleMovement.new(), "GXDKMantleMovement")
	# Off until its station's button: a grip in the air would make the player float.
	var pull := _unique_node(_add(player, GXDKWorldPullMovement.new(), "WorldPull")) \
		as GXDKWorldPullMovement
	pull.enabled = false
	# Under the body (not a pickup), the held action serves both hands.
	_unique_node(_add(player, GXDKHeldAction.new(), "HeldAction"))

	var camera := player.get_node("XROrigin3D/XRCamera3D")
	_unique_node(_add(camera, GXDKComfortVignette.new(), "Vignette"))
	var gaze := _unique_node(_add(camera, GXDKGazePointer.new(), "GazePointer")) as GXDKGazePointer
	gaze.enabled = false
	var room := _add(player.get_node("XROrigin3D"), GXDKRoom.new(), "GXDKRoom") as GXDKRoom
	room.show_planes = true

	for side: String in ["Left", "Right"]:
		var hand := player.get_node("XROrigin3D/%sCollisionHand" % side)
		var pickup := _add(hand, GXDKPickup.new(), "GXDKPickup") as GXDKPickup
		pickup.collision_mask = GXDKPhysicsLayers.PICKUP_MASK
		_add(hand, GXDKPointer.new(), "GXDKPointer")
		_add(hand, GXDKFingertipTouch.new(), "GXDKFingertipTouch")
		_add(hand, GXDKLongReach.new(), "GXDKLongReach")
		_add(hand, GXDKTrackedHandInput.new(), "GXDKTrackedHandInput")
		_unique_node(_add(hand, GXDKHandPoseSignals.new(), "%sPoseSignals" % side))
		if side == "Right":
			_add(hand, GXDKTeleport.new(), "GXDKTeleport")
		else:
			_build_wrist_panel(hand)
		_add(hand, GXDKInventoryHand.new(), "GXDKInventoryHand")
		_add(hand, GXDKHandFocus.new(), "GXDKHandFocus")
	_build_body_inventory(player.get_node("XROrigin3D"))


## A menu on the left wrist, shown when the palm faces the head; pressed with the other hand.
func _build_wrist_panel(hand: Node) -> void:
	var wrist := _unique_node(_add(hand, GXDKWristPanel.new(), "WristPanel")) as GXDKWristPanel
	wrist.position_offset = Vector3(0.0, 0.05, 0.05)
	# The left palm faces the hand's +X: the panel turns to face it.
	var menu := _add(wrist, GXDKUI2Din3D.new(), "WristMenu", Vector3(0.04, 0.0, 0.0)) \
		as GXDKUI2Din3D
	menu.rotation_degrees = Vector3(0, 90, 0)
	menu.display_size = Vector2(0.16, 0.12)
	var viewport := _viewport(menu, "WristViewport", Vector2i(320, 240))
	menu.display_viewport = viewport
	var box := _ui_box(viewport, 12)
	_ui_label(box, "Showroom", 22)
	for item: Array in [["WristReset", "Reset showroom"], ["WristVignette", "Comfort vignette"],
			["WristInspector", "Hand inspector"]]:
		var button := _unique_node(_add(box, Button.new(), item[0])) as Button
		button.text = item[1]
		button.add_theme_font_size_override("font_size", 24)
		button.size_flags_vertical = Control.SIZE_EXPAND_FILL
#endregion


#region Stations
func _build_grab() -> void:
	var s := _station("Grab", Vector3(-5, 0, -3), 0.0, "GRAB",
		"Grip near an object to take it: each one has a grab point\n"
		+ "with its finger pose, cues and a highlight.\n"
		+ "Trigger while holding the torch: light on and off (held action).")
	_table(s, Vector3(1.4, TABLE_TOP, 0.6))
	var box := _rigid_box("Box", Vector3(0.1, 0.14, 0.1), Color(0.25, 0.5, 0.85))
	await _solve_points(box, Vector3.BACK * 0.05, Vector3.BACK, [[1, false], [0, false]])
	_place(s, box, Vector3(-0.4, TABLE_TOP + 0.07, -0.35))
	var bottle := _rigid_cylinder("Bottle", 0.035, 0.2, Color(0.3, 0.7, 0.4))
	await _solve_points(bottle, Vector3.BACK * 0.035, Vector3.BACK, [[1, true]])
	_place(s, bottle, Vector3(0.0, TABLE_TOP + 0.1, -0.35))
	var torch := _unique_node(_rigid_cylinder("Torch", 0.025, 0.24, Color(0.2, 0.2, 0.22)))
	await _solve_points(torch, Vector3.BACK * 0.025, Vector3.BACK, [[1, true]])
	_place(s, torch, Vector3(0.4, TABLE_TOP + 0.12, -0.35))
	var lens := _mesh(torch, "Lens", _cylinder_mesh(0.03, 0.02), Color(1.0, 0.95, 0.6),
		Vector3(0, 0.13, 0))
	(lens.material_override as StandardMaterial3D).emission_enabled = true
	(lens.material_override as StandardMaterial3D).emission = Color(1.0, 0.9, 0.5)
	var light := _unique_node(_add(torch, SpotLight3D.new(), "TorchLight",
		Vector3(0, 0.14, 0))) as SpotLight3D
	light.rotation_degrees = Vector3(90, 0, 0)
	light.spot_range = 6.0
	light.light_energy = 4.0
	light.visible = false
	for body: Node in [box, bottle, torch]:
		_cues(body)


func _build_snap() -> void:
	var s := _station("Snap", Vector3(-2.5, 0, -3), 0.0, "SNAP",
		"Bring a battery to the charger: a ghost shows where it goes.\n"
		+ "Take it out: it is not pulled back for a moment.\n"
		+ "Only the red key opens the lock (snap point group).")
	_table(s, Vector3(1.4, TABLE_TOP, 0.6))
	_mesh(s, "Charger", _box_mesh(Vector3(0.12, 0.02, 0.12)), METAL_COLOR,
		Vector3(-0.35, TABLE_TOP + 0.01, -0.45))
	var batteries: Array[RigidBody3D] = []
	for i in 2:
		var battery := _rigid_box("Battery%d" % (i + 1), Vector3(0.05, 0.1, 0.05),
			Color(0.95, 0.75, 0.2))
		battery.add_to_group(&"showroom_battery", true)
		_place(s, battery, Vector3(-0.35 + 0.3 * i, TABLE_TOP + 0.07, -0.45 + 0.15 * i))
		_cues(battery)
		batteries.append(battery)
	var charger := _add(s, GXDKSnapZone.new(), "ChargerZone",
		Vector3(-0.35, TABLE_TOP + 0.07, -0.45)) as GXDKSnapZone
	charger.radius = 0.1
	charger.require_group = "showroom_battery"
	charger.initial_body = batteries[0]
	charger.recapture_delay = 0.6
	charger.show_preview = true
	_cues(charger)

	_static_box(s, "Lock", Vector3(0.4, TABLE_TOP + 0.1, -0.6), Vector3(0.2, 0.2, 0.1),
		METAL_COLOR)
	_unique_node(_mesh(s, "LockLight", _sphere_mesh(0.02), Color(0.8, 0.25, 0.2),
		Vector3(0.4, TABLE_TOP + 0.24, -0.6), true))
	var lock := _unique_node(_add(s, GXDKSnapZone.new(), "LockZone",
		Vector3(0.4, TABLE_TOP + 0.1, -0.5))) as GXDKSnapZone
	lock.radius = 0.08
	lock.require_snap_point_group = "showroom_red_key"
	lock.recapture_delay = 0.6
	lock.show_preview = true
	for key_name: String in ["RedKey", "BlueKey"]:
		var red := key_name == "RedKey"
		var key := _rigid_box(key_name, Vector3(0.03, 0.02, 0.1),
			Color(0.85, 0.2, 0.2) if red else Color(0.2, 0.35, 0.85))
		var point := _add(key, GXDKSnapPoint.new(), "SnapPoint", Vector3(0, 0, -0.05))
		if red:
			point.add_to_group(&"showroom_red_key", true)
		_place(s, key, Vector3(0.25 if red else 0.5, TABLE_TOP + 0.02, -0.3))
		_cues(key)


func _build_buttons_and_ui() -> void:
	var s := _station("ButtonsAndUI", Vector3(0, 0, -3), 0.0, "BUTTONS AND UI",
		"Press the red button with a fingertip: it lights the lamp.\n"
		+ "Point at the panel, or touch it, and select the name field:\n"
		+ "the virtual keyboard opens below it.")
	_table(s, Vector3(1.4, TABLE_TOP, 0.6))
	var lamp_button := _press_button(s, "LampButton", Vector3(-0.5, TABLE_TOP + 0.03, -0.3))
	lamp_button.toggle_mode = true
	_static_box(s, "LampPost", Vector3(-0.5, TABLE_TOP + 0.25, -0.65), Vector3(0.03, 0.5, 0.03),
		METAL_COLOR)
	_mesh(s, "Bulb", _sphere_mesh(0.05), Color(1.0, 0.95, 0.8),
		Vector3(-0.5, TABLE_TOP + 0.53, -0.65))
	var lamp := _unique_node(_add(s, OmniLight3D.new(), "Lamp",
		Vector3(-0.5, TABLE_TOP + 0.6, -0.55))) as OmniLight3D
	lamp.light_color = Color(1.0, 0.85, 0.6)
	lamp.light_energy = 2.0
	lamp.omni_range = 3.0
	lamp.visible = false

	var panel := _add(s, GXDKUI2Din3D.new(), "FormPanel", Vector3(0.15, 1.3, -0.65)) \
		as GXDKUI2Din3D
	panel.display_size = Vector2(0.6, 0.3)
	var viewport := _viewport(panel, "FormViewport", Vector2i(600, 300))
	panel.display_viewport = viewport
	var box := _ui_box(viewport, 16)
	_unique_node(_ui_label(box, "Type your name", 34, "Greeting"))
	var field := _unique_node(_add(box, LineEdit.new(), "NameField")) as LineEdit
	field.placeholder_text = "Name"
	field.add_theme_font_size_override("font_size", 34)
	_ui_label(box, "Enter on the keyboard submits it.", 24)

	var keyboard := _unique_node(_add(s, GXDKVirtualKeyboard3D.new(), "Keyboard",
		Vector3(0.15, TABLE_TOP + 0.2, -0.4))) as GXDKVirtualKeyboard3D
	keyboard.rotation_degrees = Vector3(-50, 0, 0)
	keyboard.open_on_start = false


func _build_hand_focus() -> void:
	var s := _station("HandFocus", Vector3(2.5, 0, -3), 0.0, "HAND FOCUS",
		"One function per hand at a time: press the button next to the box\n"
		+ "without grabbing it, or grab the box and the pointer turns off.\n"
		+ "The laser only shows on a panel.")
	_table(s, Vector3(1.4, TABLE_TOP, 0.6))
	var box := _rigid_box("FocusBox", Vector3(0.08, 0.1, 0.08), Color(0.6, 0.35, 0.75))
	_place(s, box, Vector3(-0.12, TABLE_TOP + 0.05, -0.35))
	_cues(box)
	_press_button(s, "FocusButton", Vector3(0.0, TABLE_TOP + 0.03, -0.35))
	_unique_node(_label(s, "FocusLabel", "Button pressed 0 times",
		Vector3(0, TABLE_TOP + 0.3, -0.5), 32))
	var panel := _add(s, GXDKUI2Din3D.new(), "FocusPanel", Vector3(0.4, 1.15, -0.6)) \
		as GXDKUI2Din3D
	panel.display_size = Vector2(0.3, 0.2)
	var viewport := _viewport(panel, "FocusViewport", Vector2i(300, 200))
	panel.display_viewport = viewport
	var button := _add(viewport, Button.new(), "PointMe") as Button
	button.text = "Point or touch"
	button.add_theme_font_size_override("font_size", 32)
	button.set_anchors_preset(Control.PRESET_FULL_RECT)


## A menu behind a wall (fork issue #79): the button draws the panel and the lasers on top.
func _build_always_on_top() -> void:
	var s := _station("AlwaysOnTop", Vector3(0, 0, 6.5), PI, "ALWAYS ON TOP",
		"The menu is behind the wall: point at it,\n"
		+ "then press the button to draw it and the laser on top.\n"
		+ "Only for short menus: depth looks wrong.", Vector3(-1.1, 1.75, -0.6))
	_table(s, Vector3(0.5, TABLE_TOP, 0.4))
	_press_button(s, "OnTopButton", Vector3(0.0, TABLE_TOP + 0.03, -0.35)).toggle_mode = true
	# The pointers do not collide with bodies, so the wall hides the panel but not its clicks.
	_static_box(s, "Wall", Vector3(0, 1.3, -1.3), Vector3(1.6, 1.8, 0.1), WALL_COLOR)
	var panel := _unique_node(_add(s, GXDKUI2Din3D.new(), "OnTopPanel",
		Vector3(0, 1.45, -2.0))) as GXDKUI2Din3D
	panel.display_size = Vector2(0.6, 0.3)
	var viewport := _viewport(panel, "OnTopViewport", Vector2i(600, 300))
	panel.display_viewport = viewport
	var box := _ui_box(viewport, 16)
	_unique_node(_ui_label(box, "Clicked 0 times", 34, "OnTopCount"))
	var click := _unique_node(_add(box, Button.new(), "OnTopClick")) as Button
	click.text = "Click me"
	click.add_theme_font_size_override("font_size", 34)


func _build_hand_zone() -> void:
	var s := _station("HandZone", Vector3(5, 0, -3), 0.0, "HAND ZONE",
		"Rest a hand on the pad and keep it still for a second.")
	_table(s, Vector3(1.0, TABLE_TOP, 0.6))
	_unique_node(_mesh(s, "ZonePad", _box_mesh(Vector3(0.25, 0.01, 0.25)), OFF_COLOR,
		Vector3(0, TABLE_TOP + 0.005, -0.4), true))
	var zone := _unique_node(_add(s, GXDKHandZone.new(), "HandZone",
		Vector3(0, TABLE_TOP + 0.08, -0.4))) as GXDKHandZone
	zone.max_speed = 0.05
	_add(zone, GXDKCues.new(), "Cues")
	_unique_node(_label(s, "ZoneLabel", "Rest a hand on the pad", Vector3(0, 1.15, -0.6), 32))


func _build_throw() -> void:
	var s := _station("Throw", Vector3(-5, 0, 3), PI, "THROW AND CONSTRAINTS",
		"Balls bend towards the basket (throw help). The tray stays level,\n"
		+ "the puck slides on the table, the long box scales with two hands.")
	_table(s, Vector3(1.6, TABLE_TOP, 0.6))
	for i in 3:
		var ball := _rigid(_sphere_shape(0.04), _sphere_mesh(0.04), Color(0.9, 0.45, 0.2))
		ball.name = "Ball%d" % (i + 1)
		var behaviour := _add(ball, GXDKGrabBehaviour.new(), "GXDKGrabBehaviour") \
			as GXDKGrabBehaviour
		behaviour.throw_help_group = &"showroom_throw_target"
		_place(s, ball, Vector3(-0.65 + i * 0.1, TABLE_TOP + 0.04, -0.3))
		_cues(ball)
	var tray := _rigid_box("Tray", Vector3(0.3, 0.02, 0.2), Color(0.75, 0.75, 0.78))
	var level := _add(tray, GXDKGrabBehaviour.new(), "GXDKGrabBehaviour") as GXDKGrabBehaviour
	level.lock_rotation = GXDKGrabBehaviour.Axis.X | GXDKGrabBehaviour.Axis.Z
	level.constraint_space = GXDKGrabBehaviour.ConstraintSpace.WORLD
	_place(s, tray, Vector3(-0.2, TABLE_TOP + 0.01, -0.4))
	var puck := _rigid_cylinder("Puck", 0.04, 0.03, Color(0.15, 0.15, 0.17))
	var slide := _add(puck, GXDKGrabBehaviour.new(), "GXDKGrabBehaviour") as GXDKGrabBehaviour
	slide.lock_position = GXDKGrabBehaviour.Axis.Y
	slide.lock_rotation = GXDKGrabBehaviour.Axis.X | GXDKGrabBehaviour.Axis.Z
	slide.constraint_space = GXDKGrabBehaviour.ConstraintSpace.WORLD
	_place(s, puck, Vector3(0.15, TABLE_TOP + 0.015, -0.3))
	var long_box := _rigid_box("ScalableBox", Vector3(0.36, 0.08, 0.08), Color(0.3, 0.65, 0.7))
	var scale := _add(long_box, GXDKGrabBehaviour.new(), "GXDKGrabBehaviour") \
		as GXDKGrabBehaviour
	scale.two_hand_scale = true
	_place(s, long_box, Vector3(0.5, TABLE_TOP + 0.04, -0.45))
	for body: Node in [tray, puck, long_box]:
		_cues(body)
	# The basket, 3.5 m away on the floor.
	var basket := _add(s, Node3D.new(), "Basket", Vector3(0, 0, -3.5))
	_static_box(basket, "Bottom", Vector3(0, 0.02, 0), Vector3(0.6, 0.04, 0.6), METAL_COLOR)
	for i in 4:
		var side := Vector3.FORWARD.rotated(Vector3.UP, i * PI * 0.5)
		var wall := _static_box(basket, "Side%d" % (i + 1), side * 0.29 + Vector3(0, 0.15, 0),
			Vector3(0.6, 0.3, 0.02), Color(0.85, 0.5, 0.2))
		wall.rotation.y = i * PI * 0.5
	var target := _add(basket, Node3D.new(), "ThrowTarget", Vector3(0, 0.2, 0))
	target.add_to_group(&"showroom_throw_target", true)


func _build_handles() -> void:
	var s := _station("Handles", Vector3(0, 0, 3.2), PI, "HANDLES",
		"A door (grab the lever handle, or trigger next to it), a drawer,\n"
		+ "a spring lever and a knob: they move within their limits\n"
		+ "and never push the player.", Vector3(0, 2.45, -1.0))
	# Door: hinge on the left, opens 90 degrees away from the player.
	var door := _joint(s, "Door", Vector3(-1.4, 0, -0.7), GXDKHandleJoint.Motion.HINGE,
		Vector3.UP, 0.0, 90.0)
	_piece(door, "Leaf", Vector3(0.4, 1.0, 0), Vector3(0.8, 2.0, 0.04), Color(0.75, 0.7, 0.6))
	var door_handle := _handle(door, Vector3(0.72, 1.0, 0.05), Vector3.BACK, Vector3.UP)
	door_handle.turn_node = door_handle.get_node("Mesh")
	door_handle.turn_axis = Vector3.BACK
	door_handle.turn_degrees = -40.0
	door_handle.press_action = "trigger"
	door_handle.press_radius = 0.15
	_static_box(s, "FrameLeft", Vector3(-1.45, 1.05, -0.7), Vector3(0.08, 2.1, 0.1), WALL_COLOR)
	_static_box(s, "FrameRight", Vector3(-0.55, 1.05, -0.7), Vector3(0.08, 2.1, 0.1), WALL_COLOR)
	_static_box(s, "FrameTop", Vector3(-1.0, 2.14, -0.7), Vector3(0.98, 0.08, 0.1), WALL_COLOR)
	_label(s, "DoorLabel", "Door", Vector3(-1.0, 2.3, -0.65), 32)
	# Drawer: slides 35 cm towards the player out of a low cabinet.
	_static_box(s, "Cabinet", Vector3(0.0, 0.36, -0.75), Vector3(0.5, 0.72, 0.5), TABLE_COLOR)
	var drawer := _joint(s, "Drawer", Vector3(0.0, 0.8, -0.55), GXDKHandleJoint.Motion.SLIDER,
		Vector3.BACK, 0.0, 0.35)
	_piece(drawer, "Box", Vector3(0, 0, -0.2), Vector3(0.4, 0.15, 0.4), Color(0.65, 0.5, 0.35))
	var pull := _handle(drawer, Vector3(0, 0, 0.05), Vector3.BACK, Vector3.RIGHT)
	(_cues(pull) as GXDKCues).detent_step = 0.05
	_label(s, "DrawerLabel", "Drawer", Vector3(0.0, 1.15, -0.6), 32)
	# Spring lever: ±45 degrees, back to the middle when released.
	_static_box(s, "LeverBase", Vector3(0.65, 0.45, -0.45), Vector3(0.1, 0.9, 0.1), METAL_COLOR)
	var lever := _joint(s, "Lever", Vector3(0.65, 0.9, -0.45), GXDKHandleJoint.Motion.HINGE,
		Vector3.RIGHT, -45.0, 45.0)
	lever.return_speed = 120.0
	_piece(lever, "Arm", Vector3(0, 0.15, 0), Vector3(0.03, 0.3, 0.03), METAL_COLOR)
	_handle(lever, Vector3(0, 0.3, 0), Vector3.BACK, Vector3.ZERO)
	_label(s, "LeverLabel", "Spring lever", Vector3(0.65, 1.4, -0.45), 32)
	# Knob on a plate: 0 to 180 degrees turning the wrist.
	_static_box(s, "KnobPlate", Vector3(1.3, 1.3, -0.64), Vector3(0.3, 0.3, 0.04), WALL_COLOR)
	var knob := _joint(s, "Knob", Vector3(1.3, 1.3, -0.6), GXDKHandleJoint.Motion.TWIST,
		Vector3.BACK, 0.0, 180.0)
	_mesh(knob, "Pointer", _box_mesh(Vector3(0.01, 0.05, 0.01)), BUTTON_COLOR,
		Vector3(0, 0.035, 0.03))
	var knob_handle := _handle(knob, Vector3(0, 0, 0.04), Vector3.BACK, Vector3.ZERO)
	(_cues(knob_handle) as GXDKCues).detent_step = 15.0
	_label(s, "KnobLabel", "Knob", Vector3(1.3, 1.55, -0.6), 32)


func _build_long_reach() -> void:
	var s := _station("LongReach", Vector3(-6.5, 0, -0.8), PI * 0.5, "LONG REACH",
		"Aim at a box on the shelf and grip: the left one flies to the hand,\n"
		+ "the right one stays at its distance and follows the hand.")
	_static_box(s, "Shelf", Vector3(0, 0.6, -3.2), Vector3(1.2, 1.2, 0.4), TABLE_COLOR)
	for item: Array in [["PullBox", GXDKReachable.Mode.PULL, -0.3],
			["RangeBox", GXDKReachable.Mode.HOLD_AT_RANGE, 0.3]]:
		var box := _rigid_box(item[0], Vector3(0.12, 0.12, 0.12),
			Color(0.3, 0.6, 0.9) if item[1] == GXDKReachable.Mode.PULL else Color(0.9, 0.6, 0.3))
		var reachable := _add(box, GXDKReachable.new(), "GXDKReachable") as GXDKReachable
		reachable.mode = item[1]
		_place(s, box, Vector3(item[2], 1.26, -3.2))
		_cues(box)


func _build_look_to_select() -> void:
	var s := _station("LookToSelect", Vector3(-6.5, 0, 2.2), PI * 0.5, "LOOK TO SELECT",
		"Press the button to turn on selecting by looking (dwell),\n"
		+ "then keep looking at the cube: a ring fills and it changes colour.")
	_table(s, Vector3(0.6, TABLE_TOP, 0.5))
	var button := _press_button(s, "GazeButton", Vector3(0, TABLE_TOP + 0.03, -0.35))
	button.toggle_mode = true
	_unique_node(_label(s, "GazeLabel", "Look to select: off", Vector3(0, 1.1, -0.5), 32))
	var cube := _unique_node(_static_box(s, "GazeCube", Vector3(0, 1.6, -2.0),
		Vector3(0.3, 0.3, 0.3), Color(0.3, 0.5, 0.9), true))
	cube.add_to_group(GXDKGazePointer.SELECTABLE_GROUP, true)


func _build_teleport() -> void:
	var s := _station("Teleport", Vector3(6.5, 0, -2), -PI * 0.5, "TELEPORT",
		"Click the right stick and aim: the discs are teleport spots\n"
		+ "(you arrive facing the arrow); the red floor is a no-go area.")
	_unique_node(_mesh(s, "NoGoFloor", _box_mesh(Vector3(1.6, 0.01, 1.6)),
		Color(0.8, 0.2, 0.2), Vector3(-0.5, 0.005, -2.0)))
	var area := _add(s, Area3D.new(), "NoGoArea", Vector3(-0.5, 0.25, -2.0)) as Area3D
	area.collision_layer = GXDKPhysicsLayers.ZONE
	area.collision_mask = 0
	area.monitoring = false
	area.add_to_group(&"gxdk_no_teleport", true)
	_add(area, _shape(_box_shape(Vector3(1.6, 0.5, 1.6))), "Shape")
	var far := _add(s, GXDKTeleportSpot.new(), "FarSpot", Vector3(1.0, 0, -3.0)) \
		as GXDKTeleportSpot
	far.rotation.y = PI * 0.75


func _build_mantle() -> void:
	var s := _station("Mantle", Vector3(6.5, 0, 1.5), -PI * 0.5, "CLIMB AND MANTLE",
		"Grab the top edge of the block with both hands and pull down:\n"
		+ "the body climbs; push the head over the edge to get on top.",
		Vector3(0, 2.35, -0.3))
	_static_box(s, "Ledge", Vector3(0, 0.65, -1.15), Vector3(2.0, 1.3, 1.5),
		Color(0.6, 0.45, 0.35), false, GXDKPhysicsLayers.WORLD | GXDKHandle.DEFAULT_LAYER)


func _build_walking() -> void:
	var s := _station("Walking", Vector3(6.5, 0, 6), -PI * 0.5, "WALKING",
		"Left stick walks where you look; right stick turns in 30 degree steps.\n"
		+ "Walk up the ramp and the steps; the vignette darkens the edges.")
	var ramp := _static_box(s, "Ramp", Vector3(-0.8, 0.25, -2.0), Vector3(1.0, 0.1, 2.4),
		WALL_COLOR)
	ramp.rotation.x = deg_to_rad(12.0)
	for i in 3:
		_static_box(s, "Step%d" % (i + 1), Vector3(0.8, 0.075 + 0.075 * i, -1.2 - 0.35 * i),
			Vector3(1.0, 0.15 + 0.15 * i, 0.35), WALL_COLOR)


func _build_world_pull() -> void:
	var s := _station("WorldPull", Vector3(-3, 0, 3), PI, "WORLD PULL",
		"Press the button, then grip with an empty hand and pull:\n"
		+ "the world moves the other way. Pull down to float up to the slab,\n"
		+ "turn with two hands. Press it again to walk normally.")
	_table(s, Vector3(0.6, TABLE_TOP, 0.5))
	var button := _press_button(s, "WorldPullButton", Vector3(0, TABLE_TOP + 0.03, -0.35))
	button.toggle_mode = true
	_unique_node(_label(s, "WorldPullLabel", "World pull: off", Vector3(0, 1.1, -0.5), 32))
	_static_box(s, "Platform", Vector3(0, 2.0, -2.5), Vector3(1.2, 0.2, 1.2), WALL_COLOR)


func _build_gravity_wall() -> void:
	var s := _station("GravityWall", Vector3(-7.5, 0, -6), 0.0, "GRAVITY WALL",
		"Walk into the yellow zone: its gravity pulls you onto the wall.\n"
		+ "Walk and turn on it; step off its side, teleport or reset\n"
		+ "from the wrist menu to come back.", Vector3(0, 2.4, -2.35))
	_static_box(s, "Wall", Vector3(0, 2.0, -2.5), Vector3(4.0, 4.0, 0.2), WALL_COLOR)
	_mesh(s, "ZoneFloor", _box_mesh(Vector3(4.0, 0.01, 1.5)), Color(0.95, 0.8, 0.2),
		Vector3(0, 0.005, -1.65))
	# An Area3D that replaces gravity with one towards the wall (patch P27 turns the player).
	var area := _unique_node(_add(s, Area3D.new(), "GravityZone", Vector3(0, 2.0, -1.65))) \
		as Area3D
	area.gravity_space_override = Area3D.SPACE_OVERRIDE_REPLACE
	area.gravity_direction = Vector3.FORWARD
	area.gravity = 9.8
	area.collision_layer = 0
	# Layers 1-8: the player's body and the grabbables.
	area.collision_mask = GXDKPhysicsLayers.PLAYER_BODY_MASK
	_add(area, _shape(_box_shape(Vector3(4.0, 4.0, 1.5))), "Shape")


## Five boards with the switches and readouts, with press buttons mounted on the wall.
func _build_control_wall() -> void:
	var boards := [
		["ComfortVignette", "COMFORT VIGNETTE", "Darkens the edges while\nyou walk or turn.",
			"VignetteButton", "VignetteLabel"],
		["HandInspector", "HAND INSPECTOR", "What each hand points at,\nholds and snaps.",
			"InspectorButton", "InspectorLabel"],
		["MixedReality", "MIXED REALITY", "Passthrough on the Quest;\nreal room planes.",
			"PassthroughButton", "PassthroughLabel"],
		["PhysicsMonitor", "PHYSICS MONITOR", "Awake bodies cost CPU:\nleave them to sleep.",
			"", "PhysicsLabel"],
		["TrackedHands", "TRACKED HANDS", "Put the controllers down:\npinch to grab and press.",
			"", "PoseLabel"],
	]
	for i in boards.size():
		var b: Array = boards[i]
		var s := _station(b[0], Vector3(2.8 + 1.2 * i, 0, 3.2), PI, b[1], b[2],
			Vector3(0, 1.95, -0.7))
		_static_box(s, "Board", Vector3(0, 1.1, -0.8), Vector3(1.1, 2.2, 0.1), WALL_COLOR)
		if b[3] != "":
			var button := _press_button(s, b[3], Vector3(0, 1.2, -0.73), WALL_BUTTON)
			button.toggle_mode = b[0] != "MixedReality"
			button.button_pressed = b[0] == "ComfortVignette"
		_unique_node(_label(s, b[4], "-", Vector3(0, 1.45 if b[3] != "" else 1.3, -0.74), 30))
	_unique_node(_add(_stations.get_node("HandInspector"), GXDKHandInspector.new(), "Inspector"))
	_unique_node(_add(_stations.get_node("PhysicsMonitor"), GXDKPhysicsMonitor.new(),
		"PhysicsMonitor"))
#endregion


#region Inventory
## The items of the inventory station: a scene and a definition each, saved to [constant INVENTORY]
## (the scene names its definition by id: the two cannot load each other).
func _build_inventory_items() -> Error:
	DirAccess.make_dir_recursive_absolute(INVENTORY)
	var data := [
		[&"wrench", "Wrench", [&"tool"], false, Vector3(0.04, 0.03, 0.18), Color(0.85, 0.35, 0.2), ""],
		[&"bolt", "Bolt", [&"part"], true, Vector3(0.03, 0.05, 0.03), Color(0.7, 0.72, 0.78), ""],
		[&"key", "Key", [&"key"], false, Vector3(0.03, 0.015, 0.09), Color(0.95, 0.8, 0.25),
			"showroom_inventory_key"],
	]
	for d: Array in data:
		var body := _rigid_box(String(d[1]), d[4], d[5])
		if d[6] != "":
			body.add_to_group(StringName(d[6]), true)
		var item_node := _add(body, GXDKInventoryItem.new(), "GXDKInventoryItem") as GXDKInventoryItem
		item_node.item_id = d[0]
		var cues := _add(body, GXDKCues.new(), "Cues") as GXDKCues
		cues.held_highlight = _highlight
		for child in body.get_children():
			child.owner = body
		var scene_path := INVENTORY + "%s.tscn" % d[0]
		var error := Items.save(_write_uids, Items.pack(body), scene_path)
		body.free()
		if error != OK:
			return error
		var item := GXDKItemDefinition.new()
		item.id = d[0]
		item.display_name = d[1]
		item.tags.assign(d[2])
		item.stackable = d[3]
		item.max_stack = 5 if d[3] else 1
		item.icon = Items.icon(d[5])
		item.scene = load(scene_path)
		var item_path := INVENTORY + "%s.tres" % d[0]
		error = Items.save(_write_uids, item, item_path)
		if error != OK:
			return error
		_items[d[0]] = load(item_path)
	return OK


## The player's inventory: a hip and the back, three sections, the kit's 2D view and its 3D one
## (the station's button chooses).
func _build_body_inventory(origin: Node) -> void:
	var body := _unique_node(_add(origin, GXDKBodyInventory.new(), "BodyInventory")) \
		as GXDKBodyInventory
	var inventory := _add(body, GXDKInventory.new(), "GXDKInventory") as GXDKInventory
	var sections: Array[GXDKInventorySection] = []
	for d: Array in [[&"tools", "Tools", 4, [&"tool"], [], false, Color(0.85, 0.35, 0.2)],
			[&"parts", "Parts", 6, [&"part"], [], false, Color(0.7, 0.72, 0.78)],
			[&"keys", "Keys", 2, [], [&"showroom_inventory_key"], true, Color(0.95, 0.8, 0.25)]]:
		var section := GXDKInventorySection.new()
		section.id = d[0]
		section.display_name = d[1]
		section.capacity = d[2]
		section.accept_tags.assign(d[3])
		section.accept_groups.assign(d[4])
		section.keep_until_placed = d[5]
		section.icon = Items.icon(d[6])
		sections.append(section)
	inventory.sections = sections
	var library: Array[GXDKItemDefinition] = []
	for item: GXDKItemDefinition in _items.values():
		library.append(item)
	inventory.item_library = library
	var cue_table: Dictionary[StringName, GXDKCue] = {
		GXDKCues.HAND_ENTERED: Items.cue(0.15, 0.03), GXDKCues.HAND_HELD: Items.cue(0.0),
		GXDKCues.HAND_EXITED: Items.cue(0.0), GXDKBodyInventory.CUE_ITEM_TAKEN: Items.cue(0.5),
		GXDKBodyInventory.CUE_ITEM_STORED: Items.cue(0.6, 0.06),
		GXDKBodyInventory.CUE_ITEM_REJECTED: Items.cue(0.9, 0.12),
		GXDKBodyInventory.CUE_VIEW_OPENED: Items.cue(0.3),
		GXDKBodyInventory.CUE_VIEW_CLOSED: Items.cue(0.15),
	}
	for d: Array in [["HipRight", GXDKBodySlot.Anchor.HIP_RIGHT, [&"tools"]],
			["Back", GXDKBodySlot.Anchor.BACK, [&"parts", &"keys"]]]:
		var slot := _add(body, GXDKBodySlot.new(), d[0]) as GXDKBodySlot
		slot.anchor = d[1]
		slot.sections.assign(d[2])
		var cues := _add(slot, GXDKCues.new(), "Cues") as GXDKCues
		cues.custom_cues = cue_table
	var view := (load(INVENTORY_VIEW) as PackedScene).instantiate(
		PackedScene.GEN_EDIT_STATE_INSTANCE) as GXDKInventoryView
	_add(body, view, "GXDKInventoryView")
	var view_3d := (load(INVENTORY_VIEW_3D) as PackedScene).instantiate(
		PackedScene.GEN_EDIT_STATE_INSTANCE) as GXDKInventoryView3D
	_unique_node(_add(body, view_3d, "GXDKInventoryView3D"))
	_unique_node(view)
	body.inventory = inventory
	body.view = view


func _build_inventory() -> void:
	var s := _station("Inventory", Vector3(-6.5, 0, 5.5), PI * 0.5, "BODY INVENTORY",
		"Let go of a wrench at your right hip to keep it; bolts and keys go\n"
		+ "over the shoulder, on your back. Grip at the hip or the back and pull:\n"
		+ "one item comes out, more open the view (take a tile with the other\n"
		+ "hand, or press it). A key cannot be dropped: put it in the lock.\n"
		+ "The button switches the view between the 2D panel and 3D tiles.")
	_table(s, Vector3(1.4, TABLE_TOP, 0.6))
	var spots := {&"wrench": [Vector3(-0.5, 0, -0.3), Vector3(-0.5, 0, -0.5)],
		&"bolt": [Vector3(-0.15, 0, -0.3), Vector3(-0.05, 0, -0.3), Vector3(-0.15, 0, -0.45),
			Vector3(-0.05, 0, -0.45)],
		&"key": [Vector3(0.15, 0, -0.3), Vector3(0.15, 0, -0.45)]}
	for id: StringName in spots:
		var item: GXDKItemDefinition = _items[id]
		var i := 0
		for pos: Vector3 in spots[id]:
			i += 1
			var body := item.scene.instantiate(PackedScene.GEN_EDIT_STATE_INSTANCE) as Node3D
			body.name = "%s%d" % [item.display_name, i]
			_place(s, body, pos + Vector3(0, TABLE_TOP + 0.03, 0))
	_static_box(s, "InventoryLockBox", Vector3(0.45, TABLE_TOP + 0.1, -0.6), Vector3(0.2, 0.2, 0.1),
		METAL_COLOR)
	_unique_node(_mesh(s, "InventoryLockLight", _sphere_mesh(0.02), Color(0.8, 0.25, 0.2),
		Vector3(0.45, TABLE_TOP + 0.24, -0.6), true))
	var lock := _unique_node(_add(s, GXDKSnapZone.new(), "InventoryLock",
		Vector3(0.45, TABLE_TOP + 0.1, -0.5))) as GXDKSnapZone
	lock.radius = 0.08
	lock.require_group = "showroom_inventory_key"
	lock.detection_mask = GRABBABLE_LAYERS
	lock.recapture_delay = 0.6
	lock.show_preview = true
	_unique_node(_label(s, "InventoryLabel", "", Vector3(0, 1.2, -0.65), 30))
	_press_button(s, "InventoryViewButton", Vector3(-0.5, TABLE_TOP + 0.03, -0.1)).toggle_mode = true
	_unique_node(_label(s, "InventoryViewLabel", "View: 2D panel",
		Vector3(-0.5, TABLE_TOP + 0.12, -0.1), 24))


#endregion


#region Station pieces
## A station: its title and help on a sign, and a teleport spot in front of it facing it. The
## station's -Z goes away from the player standing on the spot.
func _station(station_name: String, pos: Vector3, yaw: float, title: String, text: String,
		sign_pos := Vector3(0, 1.75, -0.9)) -> Node3D:
	var s := _add(_stations, Node3D.new(), station_name, pos) as Node3D
	s.rotation.y = yaw
	var title_label := _label(s, "Title", title, sign_pos + Vector3(0, 0.32, 0), 64)
	title_label.modulate = Color(1.0, 0.85, 0.4)
	_label(s, "Sign", text, sign_pos, 30)
	_add(s, GXDKTeleportSpot.new(), "Spot", Vector3(0, 0, 0.3))
	return s


func _table(station: Node3D, size: Vector3) -> StaticBody3D:
	return _static_box(station, "Table", Vector3(0, size.y * 0.5, -0.15 - size.z * 0.5), size,
		TABLE_COLOR)


func _press_button(parent: Node3D, button_name: String, pos: Vector3,
		basis := Basis()) -> GXDKPressButton:
	var button := _unique_node(_add(parent, GXDKPressButton.new(), button_name, pos)) \
		as GXDKPressButton
	button.basis = basis
	_mesh(button, "Base", _box_mesh(Vector3(0.07, 0.02, 0.07)), METAL_COLOR,
		Vector3(0, -0.02, 0))
	button.cap = _mesh(button, "Cap", _cylinder_mesh(0.02, 0.016), BUTTON_COLOR,
		Vector3(0, -0.008, 0))
	return button


func _joint(parent: Node3D, joint_name: String, pos: Vector3, motion: GXDKHandleJoint.Motion,
		axis: Vector3, lo: float, hi: float) -> GXDKHandleJoint:
	var joint := _add(parent, GXDKHandleJoint.new(), joint_name, pos) as GXDKHandleJoint
	joint.motion = motion
	joint.axis = axis
	joint.min_value = lo
	joint.max_value = hi
	return joint


## The moving part of a handle's piece: an AnimatableBody3D on layer 1, not grabbable.
func _piece(parent: Node3D, piece_name: String, pos: Vector3, size: Vector3, color: Color) -> void:
	var body := _add(parent, AnimatableBody3D.new(), piece_name, pos) as AnimatableBody3D
	body.sync_to_physics = false
	_add(body, _shape(_box_shape(size)), "Shape")
	_mesh(body, "Mesh", _box_mesh(size), color)


func _handle(parent: Node3D, pos: Vector3, normal: Vector3, bar: Vector3) -> GXDKHandle:
	var handle := _add(parent, GXDKHandle.new(), "Handle", pos) as GXDKHandle
	handle.palm_normal = normal
	handle.bar_axis = bar
	_add(handle, _shape(_sphere_shape(0.04)), "Shape")
	_mesh(handle, "Mesh", _sphere_mesh(0.025), METAL_COLOR)
	return handle


func _cues(target: Node) -> GXDKCues:
	var cues := _add(target, GXDKCues.new(), "Cues") as GXDKCues
	if target is PhysicsBody3D:
		cues.held_highlight = _highlight
	return cues


## Solves the grab points of a body alone at the origin (the solver needs it in the tree):
## [param hands] is a list of [hand, both_hands].
func _solve_points(body: RigidBody3D, point: Vector3, normal: Vector3, hands: Array) -> void:
	body.freeze = true
	root.add_child(body)
	await physics_frame
	for h: Array in hands:
		if not GXDKFingerPoseSolver.solve_grab_point(body, point, normal, h[0], Basis(), h[1]):
			push_error("build_showroom: no grab point on %s" % body.name)
	root.remove_child(body)
	# The solver gives its grab points to the body: they go to the scene root with the rest.
	for child in body.get_children():
		child.owner = null
	body.freeze = false


func _place(parent: Node3D, body: Node3D, pos: Vector3) -> void:
	parent.add_child(body)
	body.transform = Transform3D(Basis(), pos)
#endregion


#region Primitives
func _rigid(shape: Shape3D, mesh: Mesh, color: Color) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.collision_layer = GRABBABLE_LAYERS
	body.collision_mask = GRABBABLE_LAYERS
	_add(body, _shape(shape), "Shape")
	_mesh(body, "Mesh", mesh, color)
	return body


func _rigid_box(body_name: String, size: Vector3, color: Color) -> RigidBody3D:
	var body := _rigid(_box_shape(size), _box_mesh(size), color)
	body.name = body_name
	return body


func _rigid_cylinder(body_name: String, radius: float, height: float, color: Color) -> RigidBody3D:
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	var body := _rigid(shape, _cylinder_mesh(radius, height), color)
	body.name = body_name
	return body


func _static_box(parent: Node, body_name: String, pos: Vector3, size: Vector3, color: Color,
		local_material := false, layer := GXDKPhysicsLayers.WORLD) -> StaticBody3D:
	var body := _add(parent, StaticBody3D.new(), body_name, pos) as StaticBody3D
	body.collision_layer = layer
	_add(body, _shape(_box_shape(size)), "Shape")
	_mesh(body, "Mesh", _box_mesh(size), color, Vector3.ZERO, local_material)
	return body


func _mesh(parent: Node, mesh_name: String, mesh: Mesh, color: Color, pos := Vector3.ZERO,
		local_material := false) -> MeshInstance3D:
	var instance := _add(parent, MeshInstance3D.new(), mesh_name, pos) as MeshInstance3D
	instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	# The scripts change the colour of these: each instance of the scene gets its own.
	material.resource_local_to_scene = local_material
	instance.material_override = material
	return instance


func _shape(shape: Shape3D) -> CollisionShape3D:
	var collision := CollisionShape3D.new()
	collision.shape = shape
	return collision


func _box_shape(size: Vector3) -> BoxShape3D:
	var shape := BoxShape3D.new()
	shape.size = size
	return shape


func _sphere_shape(radius: float) -> SphereShape3D:
	var shape := SphereShape3D.new()
	shape.radius = radius
	return shape


func _box_mesh(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


func _sphere_mesh(radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	return mesh


func _cylinder_mesh(radius: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	return mesh


func _label(parent: Node, label_name: String, text: String, pos: Vector3,
		font_size: int) -> Label3D:
	var label := _add(parent, Label3D.new(), label_name, pos) as Label3D
	label.text = text
	label.font_size = font_size
	label.pixel_size = 0.0018
	label.outline_size = 10
	return label


func _viewport(parent: Node, viewport_name: String, size: Vector2i) -> SubViewport:
	var viewport := _add(parent, SubViewport.new(), viewport_name) as SubViewport
	viewport.size = size
	viewport.gui_embed_subwindows = true
	return viewport


func _ui_box(viewport: SubViewport, margin: int) -> VBoxContainer:
	var panel := _add(viewport, PanelContainer.new(), "Panel") as PanelContainer
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	var margins := _add(panel, MarginContainer.new(), "Margins") as MarginContainer
	for side: String in ["left", "top", "right", "bottom"]:
		margins.add_theme_constant_override("margin_" + side, margin)
	var box := _add(margins, VBoxContainer.new(), "Box") as VBoxContainer
	box.add_theme_constant_override("separation", margin)
	return box


func _ui_label(parent: Node, text: String, font_size: int, label_name := "") -> Label:
	var label := _add(parent, Label.new(), label_name if label_name != "" else "Label") as Label
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	return label
#endregion


#region Tree
func _add(parent: Node, node: Node, node_name: String, pos := Vector3.ZERO) -> Node:
	node.name = node_name
	if node is Node3D:
		(node as Node3D).position = pos
	parent.add_child(node, true)
	return node


func _unique_node(node: Node) -> Node:
	_unique.append(node)
	return node


## Gives every node built here to the scene root; the player's own nodes stay in its instance.
func _own(node: Node) -> void:
	for child in node.get_children():
		if child.owner == null:
			child.owner = _root
		if child.scene_file_path == "":
			_own(child)
		else:
			_own_added(child)


## Inside the player's instance, only the nodes added here (without an owner) are the scene's.
func _own_added(node: Node) -> void:
	for child in node.get_children():
		if child.owner == null:
			child.owner = _root
			_own(child)
		else:
			_own_added(child)
#endregion
