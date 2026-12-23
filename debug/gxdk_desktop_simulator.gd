#-------------------------------------------------------------------------------
# gxdk_desktop_simulator.gd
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

class_name GXDKDesktopSimulator
extends Node

## Desktop simulator: play without a headset with any scene that uses the GXDK rig.
##
## It registers in the [XRServer] a head tracker ([code]head[/code]) and two controller trackers
## ([code]left_hand[/code], [code]right_hand[/code]) and moves them with keyboard and mouse, so
## everything in GXDK that reads trackers (the [XRCamera3D], the [XRController3D]s, the
## [GXDKCollisionHand]s, [GXDKPickup], [GXDKPointer], [GXDKDirectMovement],
## [GXDKPhysicalMovementHandler]…) works as with the headset. It makes the [XRCamera3D] of the
## current [XROrigin3D] current, offers a [GXDKFreeCamera] ([kbd]F2[/kbd]) and saves screenshots
## ([kbd]F12[/kbd]).[br][br]
## [b]Usage:[/b] as an autoload (recommended; it follows the scene when it changes) or as a node
## anywhere in the scene. With [member activation] at [constant AUTO] it activates on entering the
## tree if no XR interface is initialised, and turns off by itself if one starts later. On the
## command line, [code]--gxdk-desktop[/code] forces it and [code]--gxdk-no-desktop[/code] turns it
## off. Register the autoload under another name than the class (for example
## [code]DesktopSimulator[/code]): Godot refuses an autoload named like a [code]class_name[/code].
## A scene whose root has the metadata or the group [constant DISABLE_MARK] turns it off while it is
## the current scene (for tests that move the camera or the controllers by hand).[br]
## [b]Camera:[/b] it makes its camera current when it activates and when the player changes;
## afterwards it only takes the camera back if there is none, or it is another [XRCamera3D] or its
## free camera, so a scene can switch to its own [Camera3D]. The status line only shows while its
## camera is the current one.[br]
## [b]Controllers:[/b] the active hand follows the cursor at [member hand_distance_default] from
## the eyes and points at it; the poses are in the head's space, so the hands go along with the
## gaze. Controls: [kbd]F1[/kbd] and [code]DOC/features/desktop-simulator.md[/code].[br]
## [b]Projections:[/b] while active it also registers a tracking-only [XRInterface]
## ([constant INTERFACE_NAME], never primary) that gives the [code]head[/code] tracker one
## perspective projection from the current camera's [member Camera3D.fov]. Since Godot 4.8 an
## [XRCamera3D] asks the [XRServer] for its projections every frame and renders with them; without
## an interface that answers it logs [code]p_projections.is_empty()[/code] and ignores its FOV.[br]
## [b]Hand tracking:[/b] [member hand_tracking] ([kbd]H[/kbd]) publishes an [XRHandTracker] per
## hand ([code]/user/hand_tracker/left[/code] and [code]right[/code]) with the joints of a
## [GXDKSimulatedHand] in [member hand_shapes] (open, fist, point, pinch, thumbs up), so the GXDK
## hands follow the fingers and [GXDKTrackedHandInput], [GXDKHandPoseSignals] and
## [GXDKFingertipTouch] work as with real hands. Meanwhile the controllers lose their poses and give
## no trigger or grip: the left button pinches and the middle one closes the fist.

## Emitted when it activates (trackers registered and camera set).
signal activated
## Emitted when it deactivates.
signal deactivated
## Emitted when a screenshot is saved, with its path.
signal screenshot_saved(path: String)

## When it activates.
enum Activation {
	## Only if no XR interface is initialised.
	AUTO,
	## Always. With an XR interface running, it replaces its trackers and the window stops being XR.
	ALWAYS,
	## Never.
	NEVER,
}

## Fingers of a hand on the controller, for the capacitive and proximity sensors ([kbd]T[/kbd]).
enum FingerRest {
	## Fingers away from the controller: they only touch what is pressed.
	OFF,
	## Index and thumb near the trigger and the controller's face: proximity without touch.
	NEAR,
	## Index on the trigger and thumb on the thumb rest: touch.
	TOUCHING,
}

## Which camera is seen.
enum View {
	## The player's [XRCamera3D], moved by the head tracker.
	PLAYER,
	## The [GXDKFreeCamera], separate from the player.
	FREE,
}

## Left hand.
const LEFT := 0
## Right hand.
const RIGHT := 1
## Argument that forces the simulator.
const ARG_FORCE := "--gxdk-desktop"
## Argument that turns it off.
const ARG_DISABLE := "--gxdk-no-desktop"
## Metadata (set to [code]true[/code]) or group of a scene's root that turns the simulator off while
## that scene is the current one.
const DISABLE_MARK := &"gxdk_no_desktop_simulator"
## Script of the tracking-only [XRInterface] it registers while active.
const ProjectionInterface := preload("gxdk_desktop_simulator_interface.gd")
## Name of that interface in the [XRServer].
const INTERFACE_NAME := ProjectionInterface.NAME
## Names of the controller trackers, per hand.
const CONTROLLER_TRACKERS: Array[StringName] = [&"left_hand", &"right_hand"]
## Poses published on each controller (all equal).
const CONTROLLER_POSES: Array[StringName] = [&"default", &"aim", &"grip"]
## Rest position of each hand in the head's space.
const REST_POSITIONS: Array[Vector3] = [Vector3(-0.18, -0.3, -0.45), Vector3(0.18, -0.3, -0.45)]
## Help text ([kbd]F1[/kbd]), one line per entry (in [code]gxdk_desktop_simulator_help.gd[/code]).
const HELP: Array[String] = preload("gxdk_desktop_simulator_help.gd").LINES
## When it activates by the scene (fork issue #103), in [code]gxdk_desktop_simulator_scenes.gd[/code].
const Scenes := preload("gxdk_desktop_simulator_scenes.gd")

#region Export variables
## When it activates. The command line wins over this.
@export var activation: Activation = Activation.AUTO

## Scenes whose path starts with one of these (for example [code]res://tests/[/code]) keep it off
## like [constant DISABLE_MARK], decided before it activates with the starting scene's path.
@export var disabled_path_prefixes: PackedStringArray = []

## Eye height above the [XROrigin3D], standing.
@export_range(0.5, 2.5, 0.01, "suffix:m") var head_height: float = 1.7

## Fraction of [member head_height] when crouching ([kbd]C[/kbd]).
@export_range(0.2, 1.0, 0.01) var crouch_factor: float = 0.6

## Radians of turn per mouse pixel, when looking and rotating the hand.
@export_range(0.0005, 0.02, 0.0005) var mouse_sensitivity: float = 0.004

## Degrees per second the head tilts (rolls) while [kbd]Q[/kbd] or [kbd]E[/kbd] is held.
@export_range(10.0, 360.0, 1.0, "suffix:°/s") var head_roll_speed: float = 90.0

## Initial distance of the active hand to the eyes when following the cursor.
@export_range(0.1, 1.5, 0.01, "suffix:m") var hand_distance_default: float = 0.5

## Minimum and maximum distance of a hand to the eyes (mouse wheel).
@export var hand_distance_range: Vector2 = Vector2(0.15, 1.2)

## Screenshots folder ([kbd]F12[/kbd]).
@export var screenshot_folder: String = "user://screenshots"

## Extra names for the published inputs, for a game whose action map uses its own names: each key
## (the game's action, for example [code]&"move"[/code]) is published with the value of its input
## (for example [code]&"primary"[/code]) on both controllers. An alias can also be forced with
## [method set_hand_input].
@export var action_aliases: Dictionary[StringName, StringName] = {}

## Shows the status line and the on-screen help (only while the simulator's camera is the current
## one). Turn it off before capturing the viewport by other means than [method capture_screenshot].
@export var show_hud: bool = true:
	set(value):
		show_hud = value
		_update_hud_visibility()
#endregion

#region Public variables
## Set before it enters the tree (from an earlier autoload), it decides: called with the scene's
## path (the starting scene's before there is one), [code]false[/code] keeps it off.
static var activation_filter: Callable = Callable()

## Current view. When switching to [constant FREE], the free camera starts where the head is.
var view: View = View.PLAYER:
	set(value):
		view = value
		_apply_view()

## Hand moved by the mouse and the buttons ([constant LEFT] or [constant RIGHT]). When it
## changes, the cursor goes to it.
var active_hand: int = RIGHT:
	set(value):
		active_hand = clampi(value, LEFT, RIGHT)
		_warp_to_hand(active_hand)

## Locked trigger ([code]x[/code]) and grip ([code]y[/code]) of each hand (0..1), those of
## [kbd]Shift[/kbd]/[kbd]Alt[/kbd] + wheel. The mouse and [kbd]G[/kbd] raise them to 1 while
## pressed. They are published on the next frame (or when calling [method set_hand_input]).
var analog_levels: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]

## Fingers of each hand on the controller ([kbd]T[/kbd]): from [constant FingerRest.NEAR] the
## controller gives [code]trigger_proximity[/code] and [code]thumb_proximity[/code], and with
## [constant FingerRest.TOUCHING] also [code]trigger_touch[/code] and
## [code]thumbrest_touch[/code]. They are published like [member analog_levels].
var finger_rest: Array[FingerRest] = [FingerRest.OFF, FingerRest.OFF]

## Hand tracking instead of controllers ([kbd]H[/kbd]): an [XRHandTracker] per hand with the
## joints of [member hand_shapes], and the controllers without poses, trigger or grip.
var hand_tracking: bool = false:
	set(value):
		hand_tracking = value
		_update_hand_trackers()
		_update()

## Tilt of the head around the gaze in degrees, positive to the left ([kbd]Q[/kbd] and [kbd]E[/kbd]
## held, [kbd]X[/kbd] levels it). It stays when the head turns.
var head_roll: float = 0.0

## Shape of each tracked hand ([kbd]P[/kbd] cycles the active one's); the middle button closes the
## fist while held.
var hand_shapes: Array[GXDKSimulatedHand.Shape] = [GXDKSimulatedHand.Shape.OPEN,
	GXDKSimulatedHand.Shape.OPEN]

## Pinch of each tracked hand (0..1), blended over its shape ([kbd]Shift[/kbd] + wheel, [kbd]G[/kbd]
## locks it at 1); the left button pinches fully while held. Published like
## [member analog_levels].
var pinch_levels: Array[float] = [0.0, 0.0]

## Linked hands ([kbd]L[/kbd]): the other hand moves with the active one (a two-hand pull).
var linked_hands: bool = false

## Crouched head ([kbd]C[/kbd]): at [member crouch_factor] of [member head_height].
var crouched: bool = false:
	set(value):
		crouched = value
		_update()
#endregion

#region Private variables
var _active: bool = false
var _mode: Activation = Activation.AUTO
var _viewport_was_xr: bool = false
var _head_yaw: float = 0.0
var _head_pitch: float = 0.0
# Hand poses in the head's space.
var _hands: Array[Transform3D] = [Transform3D(), Transform3D()]
var _hand_distance: Array[float] = [0.5, 0.5]
var _hand_rotation: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _last_hand_origin: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _grip_locked: Array[bool] = [false, false]
var _input_overrides: Array[Dictionary] = [{}, {}]
var _sent_inputs: Array[Dictionary] = [{}, {}]
var _head_tracker: XRPositionalTracker
var _interface: XRInterfaceExtension
var _controller_trackers: Array[XRControllerTracker] = []
var _hand_trackers: Array[XRHandTracker] = []
var _replaced_trackers: Array[XRTracker] = []
var _origins: Array[XROrigin3D] = []
var _origin: XROrigin3D
var _free_camera: GXDKFreeCamera
var _hud: CanvasLayer
var _hud_label: Label
var _help_visible: bool = false
# "" (the mouse moves the hand), "look" (looking) or "rotate" (rotating the hand).
var _mouse_grab: String = ""
var _mouse_before := Vector2.ZERO
# Origin whose camera was last claimed: a new one is claimed even from another camera.
var _claimed_origin: XROrigin3D
# Last current scene seen, to apply DISABLE_MARK when it changes.
var _scene: Node
# Per hand, the body slot it was last sent to with B (-1: none).
var _body_slot_index: Array[int] = [-1, -1]
#endregion


#region Public functions
## Saves a screenshot of [param viewport] to [param path] (PNG). It waits for the next draw.
## Without a window ([code]--headless[/code]) it returns [constant ERR_UNAVAILABLE].
static func capture_viewport(viewport: Viewport, path: String) -> Error:
	if DisplayServer.get_name() == "headless":
		return ERR_UNAVAILABLE
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	await RenderingServer.frame_post_draw
	var img := viewport.get_texture().get_image()
	if not img:
		return ERR_UNAVAILABLE
	return img.save_png(path)


## [code]true[/code] if [param scene] turns the simulator off: its root has the metadata
## [constant DISABLE_MARK] set to [code]true[/code] or is in that group.
static func is_disabled_in(scene: Node) -> bool:
	return scene != null and (scene.is_in_group(DISABLE_MARK) or bool(scene.get_meta(DISABLE_MARK,
		false)))


## [code]true[/code] if the simulator is active.
func is_active() -> bool:
	return _active


## Activates the simulator now, without looking at [member activation] (if an XR interface is
## running, like [constant ALWAYS]).
func activate() -> void:
	if _active or not is_inside_tree():
		return
	if Scenes.xr_running():
		_mode = Activation.ALWAYS
	_active = true
	_viewport_was_xr = get_viewport().use_xr
	get_viewport().use_xr = false
	_create_trackers()
	_add_interface()
	reset_hands()
	for o in get_tree().root.find_children("*", "XROrigin3D", true, false):
		_on_node_added(o)
	get_tree().node_added.connect(_on_node_added)
	_free_camera = GXDKFreeCamera.new()
	_free_camera.name = "GXDKFreeCamera"
	_free_camera.near = 0.02
	_free_camera.input_enabled = false
	add_child(_free_camera)
	_create_hud()
	set_process(true)
	set_process_unhandled_input(true)
	_update()
	print("GXDKDesktopSimulator: active (F1 help, F2 free camera, F12 screenshot)")
	activated.emit()


## Deactivates the simulator: removes its trackers and gives back those it replaced.
func deactivate() -> void:
	if not _active:
		return
	_active = false
	# _process() keeps running to watch scene changes (DISABLE_MARK).
	set_process_unhandled_input(false)
	_claimed_origin = null
	_set_mouse_grab("")
	if get_tree() and get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)
	XRServer.remove_tracker(_head_tracker)
	for t in _controller_trackers:
		XRServer.remove_tracker(t)
	_controller_trackers.clear()
	_remove_hand_trackers()
	_remove_interface()
	_head_tracker = null
	for t in _replaced_trackers:
		XRServer.add_tracker(t)
	_replaced_trackers.clear()
	if _free_camera:
		_free_camera.queue_free()
		_free_camera = null
	if _hud:
		_hud.queue_free()
		_hud = null
		_hud_label = null
	_origins.clear()
	_origin = null
	if _viewport_was_xr and is_inside_tree():
		get_viewport().use_xr = true
	deactivated.emit()


## [XROrigin3D] the simulator follows: the window's current one.
func get_origin() -> XROrigin3D:
	return _origin


## [XRCamera3D] of the [XROrigin3D] the simulator follows.
func get_xr_camera() -> XRCamera3D:
	if not _origin:
		return null
	for c in _origin.get_children():
		if c is XRCamera3D:
			return c
	return null


## Free camera ([kbd]F2[/kbd]); [code]null[/code] if the simulator is not active.
func get_free_camera() -> GXDKFreeCamera:
	return _free_camera


## Head pose in the [XROrigin3D]'s space (the one the [code]head[/code] tracker receives).
func get_head_transform() -> Transform3D:
	var h := head_height * (crouch_factor if crouched else 1.0)
	var e := Vector3(_head_pitch, _head_yaw, deg_to_rad(head_roll))
	return Transform3D(Basis.from_euler(e), Vector3(0, h, 0))


## Turns the head: [param yaw_deg] to the left and [param pitch_deg] up.
func set_head_rotation(yaw_deg: float, pitch_deg: float) -> void:
	_head_yaw = deg_to_rad(yaw_deg)
	_head_pitch = clampf(deg_to_rad(pitch_deg), -1.45, 1.45)
	_update()


## Turns the head to look at [param target] (in the world).
func look_at_point(target: Vector3) -> void:
	var local := _origin_global().affine_inverse() * target - get_head_transform().origin
	if local.length() < 0.001:
		return
	_head_yaw = atan2(-local.x, -local.z)
	_head_pitch = clampf(atan2(local.y, Vector2(local.x, local.z).length()), -1.45, 1.45)
	_update()


## Pose of hand [param hand] in the head's space.
func get_hand_transform(hand: int) -> Transform3D:
	return _hands[hand]


## Puts hand [param hand] at [param pose], in the head's space (it stays there when looking).
func set_hand_transform(hand: int, pose: Transform3D) -> void:
	_hands[hand] = pose
	_hand_distance[hand] = clampf(pose.origin.length(), hand_distance_range.x,
		hand_distance_range.y)
	_update()


## Pose of hand [param hand] in the world.
func get_hand_global_transform(hand: int) -> Transform3D:
	return _origin_global() * get_head_transform() * _hands[hand]


## Puts hand [param hand] at [param pose], in the world.
func set_hand_global_transform(hand: int, pose: Transform3D) -> void:
	set_hand_transform(hand,
		(_origin_global() * get_head_transform()).affine_inverse() * pose)


## Sends hand [param hand] to the next [GXDKBodySlot] (group [constant GXDKBodySlot.GROUP], in tree
## order), keeping its rotation; after the last one it goes back to rest. What [kbd]B[/kbd] does.
## Returns the slot, or null at rest.
func next_body_slot(hand: int) -> Node3D:
	var slots: Array[Node3D] = []
	if is_inside_tree():
		for n in get_tree().get_nodes_in_group(GXDKBodySlot.GROUP):
			if n is Node3D and (n as Node3D).is_visible_in_tree():
				slots.push_back(n)
	_body_slot_index[hand] += 1
	if _body_slot_index[hand] >= slots.size():
		_body_slot_index[hand] = -1
		_hand_distance[hand] = hand_distance_default
		_place_hand(hand, REST_POSITIONS[hand])
		_update()
		return null
	var slot := slots[_body_slot_index[hand]]
	var pose := get_hand_global_transform(hand)
	set_hand_global_transform(hand, Transform3D(pose.basis, slot.global_position))
	return slot


## Puts both hands back to rest, without rotations.
func reset_hands() -> void:
	for h in 2:
		_hand_rotation[h] = Vector3.ZERO
		_hand_distance[h] = hand_distance_default
		_place_hand(h, REST_POSITIONS[h])
		_last_hand_origin[h] = Vector3.INF
	_update()


## Locks or releases the grip of [param hand] (what [kbd]G[/kbd] does).
func set_grip_locked(hand: int, locked: bool) -> void:
	_grip_locked[hand] = locked
	_update()


## [code]true[/code] if the grip of [param hand] is locked.
func is_grip_locked(hand: int) -> bool:
	return _grip_locked[hand]


## Forces input [param input_name] of controller [param hand] to [param value] (it wins over the
## keyboard) until [method clear_hand_inputs]. The names are those of GXDK's action map
## ([code]trigger[/code], [code]grip[/code], [code]primary[/code], [code]ax_button[/code]…).
func set_hand_input(hand: int, input_name: StringName, value: Variant) -> void:
	_input_overrides[hand][input_name] = value
	_update()


## Removes the inputs forced with [method set_hand_input].
func clear_hand_inputs(hand: int) -> void:
	_input_overrides[hand].clear()
	_update()


## Saves a screenshot of the window, without the status line. Without [param path], in
## [member screenshot_folder] with the date. Returns the path, or [code]""[/code] if it failed.
func capture_screenshot(path: String = "") -> String:
	if path == "":
		var stamp := Time.get_datetime_string_from_system().replace(":", "-")
		path = screenshot_folder.path_join("gxdk_%s_%03d.png" % [stamp,
			Time.get_ticks_msec() % 1000])
	var hud_visible := _hud != null and _hud.visible
	if _hud:
		_hud.visible = false
	var err: Error = await capture_viewport(get_viewport(), path)
	if _hud:
		_hud.visible = hud_visible
	if err != OK:
		push_warning("GXDKDesktopSimulator: could not save the screenshot (%s)" %
			error_string(err))
		return ""
	print("GXDKDesktopSimulator: screenshot at ", ProjectSettings.globalize_path(path))
	screenshot_saved.emit(path)
	return path
#endregion


#region Private functions
func _ready() -> void:
	set_process(false)
	set_process_unhandled_input(false)
	if Engine.is_editor_hint():
		return
	_mode = Scenes.requested_activation(activation) as Activation
	if _mode == Activation.NEVER:
		return
	# Watches scene changes from here on, active or not.
	set_process(true)
	_scene = get_tree().current_scene
	# Godot starts OpenXR before the scripts (if enabled in the project), so here it is already
	# known. As an autoload, this happens before the scene: the player finds the trackers in its
	# _ready(). If an interface starts later (GXDKStartXR), _process() turns it off.
	if _mode == Activation.AUTO and Scenes.xr_running():
		print_verbose("GXDKDesktopSimulator: an XR interface is running, not activating")
		return
	if _scene_disables(_scene):
		print("GXDKDesktopSimulator: off in this scene (%s)" % DISABLE_MARK)
		return
	activate()


func _exit_tree() -> void:
	deactivate()


func _apply_view() -> void:
	_set_mouse_grab("")
	if not _active:
		return
	var cam := get_xr_camera()
	if view == View.FREE:
		if cam:
			_free_camera.global_transform = cam.global_transform
		_free_camera.input_enabled = true
		_free_camera.current = true
	else:
		_free_camera.input_enabled = false
		if cam:
			cam.current = true
	_update()


func _warp_to_hand(hand: int) -> void:
	var cam := get_xr_camera()
	if _active and cam and view == View.PLAYER:
		var at := cam.global_transform * _hands[hand].origin
		if not cam.is_position_behind(at):
			Input.warp_mouse(cam.unproject_position(at))
	_update()


# True if [param scene] keeps the simulator off: its DISABLE_MARK, or its path (the starting
# scene's before there is one) by disabled_path_prefixes or activation_filter.
func _scene_disables(scene: Node) -> bool:
	return is_disabled_in(scene) or Scenes.path_disabled(scene.scene_file_path if scene \
		else Scenes.starting_scene_path(), disabled_path_prefixes, activation_filter)


func _create_trackers() -> void:
	_head_tracker = XRPositionalTracker.new()
	_head_tracker.name = &"head"
	_head_tracker.type = XRServer.TRACKER_HEAD
	_add_tracker(_head_tracker)
	for h in 2:
		var t := XRControllerTracker.new()
		t.name = CONTROLLER_TRACKERS[h]
		t.hand = XRPositionalTracker.TRACKER_HAND_LEFT if h == LEFT \
			else XRPositionalTracker.TRACKER_HAND_RIGHT
		_add_tracker(t)
		_controller_trackers.append(t)
	for h in 2:
		_sent_inputs[h].clear()
	_update_hand_trackers()


# Registers the tracking-only interface that gives the XRCamera3D its projection (Godot 4.8+).
func _add_interface() -> void:
	if _interface:
		return
	_interface = ProjectionInterface.new(self)
	XRServer.add_interface(_interface)
	_interface.initialize()


func _remove_interface() -> void:
	if not _interface:
		return
	_interface.uninitialize()
	XRServer.remove_interface(_interface)
	_interface = null


# Registers or removes the hand trackers to match hand_tracking (only while active).
func _update_hand_trackers() -> void:
	var wanted := hand_tracking and _active
	if wanted and _hand_trackers.is_empty():
		for h in 2:
			var t := GXDKSimulatedHand.make_tracker(h)
			_add_tracker(t)
			_hand_trackers.append(t)
	elif not wanted and not _hand_trackers.is_empty():
		_remove_hand_trackers()


# The XRServer emits tracker_removed before it removes the tracker, so a GXDKCollisionHand keeps
# it: they lose their data first, as a real hand that stops being tracked.
func _remove_hand_trackers() -> void:
	for t in _hand_trackers:
		t.has_tracking_data = false
		t.invalidate_pose(&"default")
		XRServer.remove_tracker(t)
	_hand_trackers.clear()


func _add_tracker(tracker: XRTracker) -> void:
	var old := XRServer.get_tracker(tracker.name)
	if old:
		_replaced_trackers.append(old)
		XRServer.remove_tracker(old)
	XRServer.add_tracker(tracker)


func _on_node_added(node: Node) -> void:
	var origin := node as XROrigin3D
	if origin and not _origins.has(origin):
		_origins.append(origin)


func _refresh_origin() -> void:
	if _origin and is_instance_valid(_origin) and _origin.is_inside_tree() and _origin.current:
		return
	# Untyped parameter: a freed origin is no longer an XROrigin3D. assign() keeps the array's
	# type (filter() returns an untyped one).
	_origins.assign(_origins.filter(func(o: Variant) -> bool:
		return is_instance_valid(o) and (o as Node).is_inside_tree()))
	_origin = null
	for o in _origins:
		if o.current:
			_origin = o
			return
	if not _origins.is_empty():
		_origin = _origins[0]
		_origin.current = true


func _origin_global() -> Transform3D:
	_refresh_origin()
	return _origin.global_transform if _origin else Transform3D()


func _place_hand(hand: int, position_in_head: Vector3) -> void:
	var dir := position_in_head.normalized()
	var aim := Basis()
	if dir != Vector3.ZERO and absf(dir.y) < 0.99:
		aim = Basis.looking_at(dir, Vector3.UP)
	_hands[hand] = Transform3D(aim * Basis.from_euler(_hand_rotation[hand]), position_in_head)


func _process(delta: float) -> void:
	_check_scene()
	if not _active:
		return
	if _mode == Activation.AUTO and Scenes.xr_running():
		print("GXDKDesktopSimulator: an XR interface started, deactivating")
		deactivate()
		return
	_refresh_origin()
	_claim_camera()
	_update(delta)


# When the current scene changes, applies its DISABLE_MARK: off in a marked scene, on again in the
# next one (unless an XR interface runs with AUTO). A call to activate() in a marked scene stays.
func _check_scene() -> void:
	var scene := get_tree().current_scene
	if scene == _scene:
		return
	_scene = scene
	if not scene:
		return
	if _scene_disables(scene):
		if _active:
			print("GXDKDesktopSimulator: off in this scene (%s)" % DISABLE_MARK)
			deactivate()
	elif not _active and _mode != Activation.NEVER \
			and not (_mode == Activation.AUTO and Scenes.xr_running()):
		activate()


# Makes the simulator's camera current: always for a new player, afterwards only if there is no
# current camera, or it is another XRCamera3D or the free camera (a scene's own Camera3D wins).
func _claim_camera() -> void:
	var wanted: Camera3D = get_xr_camera() if view == View.PLAYER else _free_camera
	if not wanted:
		return
	var current := get_viewport().get_camera_3d()
	if current != wanted and (_origin != _claimed_origin or current == null \
			or current is XRCamera3D or current == _free_camera):
		wanted.current = true
	_claimed_origin = _origin


# Publishes the poses and inputs on the trackers and updates the status line.
func _update(delta: float = 0.0) -> void:
	if not _active:
		return
	if delta > 0.0 and view == View.PLAYER:
		var tilt := _axis(KEY_Q, KEY_E)
		if tilt != 0.0:
			head_roll = wrapf(head_roll + tilt * head_roll_speed * delta, -180.0, 180.0)
	var head := get_head_transform()
	_head_tracker.set_pose(&"default", head, Vector3.ZERO, Vector3.ZERO,
		XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	for h in 2:
		var pose := head * _hands[h]
		var velocity := Vector3.ZERO
		if delta > 0.0 and _last_hand_origin[h] != Vector3.INF:
			velocity = (pose.origin - _last_hand_origin[h]) / delta
		_last_hand_origin[h] = pose.origin
		for p in CONTROLLER_POSES:
			if hand_tracking:
				_controller_trackers[h].invalidate_pose(p)
			else:
				_controller_trackers[h].set_pose(p, pose, velocity, Vector3.ZERO,
					XRPose.XR_TRACKING_CONFIDENCE_HIGH)
		if h < _hand_trackers.size():
			var shape := hand_shapes[h]
			var pinch := pinch_levels[h]
			if view == View.PLAYER and h == active_hand:
				if Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
					shape = GXDKSimulatedHand.Shape.FIST
				if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
					pinch = 1.0
			GXDKSimulatedHand.publish(_hand_trackers[h], pose,
				GXDKSimulatedHand.get_joints(h, shape, pinch), velocity)
		_send_inputs(h)
	_update_hud()


func _send_inputs(hand: int) -> void:
	var inputs := _read_inputs(hand)
	inputs.merge(_input_overrides[hand], true)
	for alias: StringName in action_aliases:
		var source: StringName = action_aliases[alias]
		if inputs.has(source) and not _input_overrides[hand].has(alias):
			inputs[alias] = inputs[source]
	var sent := _sent_inputs[hand]
	# A forced input that is gone (and the keyboard does not give) returns to its rest value.
	for k: StringName in sent:
		if not inputs.has(k):
			inputs[k] = type_convert(null, typeof(sent[k]))
	for k: StringName in inputs:
		var v: Variant = inputs[k]
		if not sent.has(k) or sent[k] != v:
			_controller_trackers[hand].set_input(k, v)
			sent[k] = v


func _read_inputs(hand: int) -> Dictionary:
	var playing := view == View.PLAYER
	var active := playing and hand == active_hand
	var stick := Vector2.ZERO
	if playing:
		if hand == LEFT:
			stick = Vector2(_axis(KEY_D, KEY_A), _axis(KEY_W, KEY_S))
		else:
			stick = Vector2(_axis(KEY_RIGHT, KEY_LEFT), _axis(KEY_UP, KEY_DOWN))
		stick = stick.limit_length(1.0)
	var levels := analog_levels[hand].clamp(Vector2.ZERO, Vector2.ONE)
	var trigger := 1.0 if active and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) \
		else levels.x
	var grip := 1.0 if _grip_locked[hand] or \
		(active and Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE)) else levels.y
	if hand_tracking:
		# The hands have no trigger or grip: the mouse buttons bend the fingers.
		trigger = 0.0
		grip = 0.0
	var ax := active and Input.is_physical_key_pressed(KEY_1)
	var by := active and Input.is_physical_key_pressed(KEY_2)
	var click := active and Input.is_physical_key_pressed(KEY_3)
	var menu := active and Input.is_physical_key_pressed(KEY_4)
	var rest := finger_rest[hand]
	var touching := rest == FingerRest.TOUCHING
	var near := rest != FingerRest.OFF
	var thumbrest := touching or (active and Input.is_physical_key_pressed(KEY_5))
	var stick_touch := click or stick != Vector2.ZERO
	var thumb := ax or by or stick_touch or thumbrest
	var trigger_touch := trigger > 0.0 or touching
	return {
		&"trigger": trigger, &"trigger_click": trigger > 0.5, &"trigger_touch": trigger_touch,
		&"trigger_proximity": trigger_touch or near,
		&"grip": grip, &"grip_click": grip > 0.5,
		&"primary": stick, &"primary_click": click, &"primary_touch": stick_touch,
		&"ax_button": ax, &"ax_touch": ax, &"by_button": by, &"by_touch": by,
		&"menu_button": menu, &"thumbrest_touch": thumbrest, &"thumb_touch": thumb,
		&"thumb_proximity": thumb or near,
	}


func _axis(positive: Key, negative: Key) -> float:
	return float(Input.is_physical_key_pressed(positive)) - \
		float(Input.is_physical_key_pressed(negative))


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key:
		_on_key(key)
		return
	if view != View.PLAYER:
		return
	var button := event as InputEventMouseButton
	if button:
		_on_mouse_button(button)
		return
	var motion := event as InputEventMouseMotion
	if motion:
		_on_mouse_motion(motion)


func _on_key(key: InputEventKey) -> void:
	if key.echo:
		return
	if key.physical_keycode == KEY_CTRL:
		if key.pressed and view == View.PLAYER and _mouse_grab == "":
			_set_mouse_grab("rotate")
		elif not key.pressed and _mouse_grab == "rotate":
			_set_mouse_grab("")
		return
	if not key.pressed:
		return
	match key.physical_keycode:
		KEY_F1:
			_help_visible = not _help_visible
		KEY_F2:
			view = View.FREE if view == View.PLAYER else View.PLAYER
		KEY_F12:
			capture_screenshot()
	if view != View.PLAYER:
		_update_hud()
		return
	match key.physical_keycode:
		KEY_TAB:
			active_hand = RIGHT if active_hand == LEFT else LEFT
		KEY_G:
			if hand_tracking:
				pinch_levels[active_hand] = 0.0 if pinch_levels[active_hand] > 0.5 else 1.0
			else:
				_grip_locked[active_hand] = not _grip_locked[active_hand]
		KEY_H:
			hand_tracking = not hand_tracking
		KEY_P:
			if hand_tracking:
				hand_shapes[active_hand] = ((hand_shapes[active_hand] + 1)
					% GXDKSimulatedHand.Shape.size()) as GXDKSimulatedHand.Shape
		KEY_T:
			finger_rest[active_hand] = ((finger_rest[active_hand] + 1) % 3) as FingerRest
		KEY_R:
			reset_hands()
		KEY_B:
			next_body_slot(active_hand)
		KEY_L:
			linked_hands = not linked_hands
		KEY_C:
			crouched = not crouched
		KEY_X:
			head_roll = 0.0
	_update()


func _on_mouse_button(button: InputEventMouseButton) -> void:
	var h := active_hand
	match button.button_index:
		MOUSE_BUTTON_RIGHT:
			if button.pressed:
				_set_mouse_grab("look")
			elif _mouse_grab == "look":
				_set_mouse_grab("")
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if not button.pressed:
				return
			var step := 1.0 if button.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0
			if hand_tracking and button.shift_pressed:
				pinch_levels[h] = snappedf(clampf(pinch_levels[h] + 0.1 * step, 0.0, 1.0), 0.1)
			elif button.shift_pressed or button.alt_pressed:
				var add := Vector2(0.1 * step, 0.0) if button.shift_pressed \
					else Vector2(0.0, 0.1 * step)
				analog_levels[h] = (analog_levels[h] + add).snapped(Vector2(0.1, 0.1)) \
					.clamp(Vector2.ZERO, Vector2.ONE)
			elif button.ctrl_pressed:
				_hand_rotation[h].z += step * 0.15
				_place_hand(h, _hands[h].origin)
			else:
				_hand_distance[h] = clampf(_hand_distance[h] * (1.0 + 0.08 * step),
					hand_distance_range.x, hand_distance_range.y)
				_move_active_hand(_hands[h].origin.normalized() * _hand_distance[h])
			_update()


func _on_mouse_motion(motion: InputEventMouseMotion) -> void:
	var h := active_hand
	match _mouse_grab:
		"look":
			_head_yaw -= motion.relative.x * mouse_sensitivity
			_head_pitch = clampf(_head_pitch - motion.relative.y * mouse_sensitivity, -1.45, 1.45)
		"rotate":
			_hand_rotation[h].y -= motion.relative.x * mouse_sensitivity
			_hand_rotation[h].x -= motion.relative.y * mouse_sensitivity
			_place_hand(h, _hands[h].origin)
		_:
			var cam := get_xr_camera()
			if not cam:
				return
			var dir := cam.project_local_ray_normal(motion.position)
			if dir.is_zero_approx():
				return
			_move_active_hand(dir.normalized() * _hand_distance[h])
	_update()


# Places the active hand at [param at] (head space); with linked_hands, the other moves as much.
func _move_active_hand(at: Vector3) -> void:
	var other := LEFT if active_hand == RIGHT else RIGHT
	var to := _hands[other].origin + at - _hands[active_hand].origin
	_place_hand(active_hand, at)
	if linked_hands:
		_hand_distance[other] = to.length()
		_place_hand(other, to)


func _set_mouse_grab(mode: String) -> void:
	if mode == _mouse_grab:
		return
	if _mouse_grab == "":
		_mouse_before = get_viewport().get_mouse_position()
	_mouse_grab = mode
	if mode == "":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		Input.warp_mouse(_mouse_before)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _create_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.name = "GXDKDesktopSimulatorHUD"
	_hud.layer = 100
	_hud.visible = show_hud
	add_child(_hud)
	_hud_label = Label.new()
	_hud_label.position = Vector2(10, 8)
	_hud_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_label.add_theme_font_size_override("font_size", 14)
	_hud_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_hud_label.add_theme_constant_override("outline_size", 4)
	_hud.add_child(_hud_label)


# The status line only shows with show_hud and while the simulator's camera is the current one.
func _update_hud_visibility() -> void:
	if not _hud or not is_inside_tree():
		return
	var current := get_viewport().get_camera_3d()
	var own := current != null and (current == _free_camera or current == get_xr_camera())
	_hud.visible = show_hud and own


func _update_hud() -> void:
	if not _hud_label:
		return
	_update_hud_visibility()
	var text := "GXDK without headset · view: %s · active hand: %s · locked grip: %s · F1 help" % [
		"player" if view == View.PLAYER else "free camera",
		"left" if active_hand == LEFT else "right",
		"/".join([("L" if _grip_locked[LEFT] else "-"), ("R" if _grip_locked[RIGHT] else "-")])]
	var h := active_hand
	if hand_tracking:
		text += " · hands: %s" % GXDKSimulatedHand.SHAPE_NAMES[hand_shapes[h]]
		if pinch_levels[h] > 0.0:
			text += ", pinch %.1f" % pinch_levels[h]
	elif analog_levels[h] != Vector2.ZERO:
		text += " · trigger %.1f, grip %.1f" % [analog_levels[h].x, analog_levels[h].y]
	if finger_rest[h] != FingerRest.OFF:
		text += " · fingers %s" % ("near" if finger_rest[h] == FingerRest.NEAR else "touching")
	text += " · linked hands" if linked_hands else ""
	if crouched:
		text += " · crouched"
	if _help_visible:
		text += "\n" + "\n".join(HELP)
	if _hud_label.text != text:
		_hud_label.text = text
#endregion
