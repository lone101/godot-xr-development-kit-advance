#-------------------------------------------------------------------------------
# test_mixed_reality.gd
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

## Headless test of mixed reality (fork issue #37):
## [br]1. [GXDKPassthrough] with a fake [XRInterface]: no interface, not initialized, opaque only,
## alpha blend and additive; turning it on and off (blend mode and transparent viewport); and the
## transparent copy of an environment.
## [br]2. [GXDKStaging] with [member GXDKStaging.start_in_passthrough]: without a passthrough
## capable interface nothing changes; with the fake one, [GXDKStartXR] turns passthrough on and
## off with its signal, and the staging swaps the loading screen camera's and the stage's
## environments for transparent copies (also on a stage loaded with passthrough on) and puts them
## back.
## [br]3. [GXDKRoom] with fake OpenXR plane, anchor and marker trackers in the [XRServer]: planes
## found before and after entering the tree, labels, moves, removal, floor height, nearest plane,
## colliders and debug meshes, the room mesh, planes added by the game, anchors (tracked, local
## and removed) and leaving the tree.
## Usage: [code]res://tests/test_mixed_reality.tscn[/code]

const Bench := preload("res://tests/gxdk_test_bench.gd")
const STAGING_SCENE := "res://addons/godot-xr-development-kit/staging/gxdk_staging.tscn"
const STAGE_SCENE := "res://tests/gxdk_test_stage.tscn"
const STAGE_ENVIRONMENT_SCENE := "res://tests/gxdk_test_stage_environment.tscn"
## Maximum time of a scene change before treating it as hung.
const TIMEOUT_MSEC := 20000
## Tolerance of positions, in metres.
const TOLERANCE := 0.001
## Global position of the XROrigin3D in the room test, so room and global spaces differ.
const ORIGIN_POSITION := Vector3(2.0, 0.0, 1.0)


## An initialized XR interface whose blend modes the test chooses. Godot calls none of these
## functions; GXDKPassthrough calls them by name, so the script's versions are used.
class FakeXRInterface:
	extends XRInterfaceExtension

	var initialized : bool = true
	var modes : Array = [
		XRInterface.XR_ENV_BLEND_MODE_OPAQUE, XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND]
	var blend_mode : int = XRInterface.XR_ENV_BLEND_MODE_OPAQUE

	func _get_name() -> StringName:
		return &"GXDKTestFakeXR"

	func _is_initialized() -> bool:
		return initialized

	@warning_ignore("native_method_override")
	func get_supported_environment_blend_modes() -> Array:
		return modes

	@warning_ignore("native_method_override")
	func set_environment_blend_mode(mode : XRInterface.EnvironmentBlendMode) -> bool:
		if not initialized or not mode in modes:
			return false
		blend_mode = mode
		return true


var _failures: Array[String] = []
var _staging: GXDKStaging
var _passthrough_signals: Array[bool] = []
var _room_events: Array[String] = []
var _trackers: Array[XRPositionalTracker] = []


func _ready() -> void:
	_test_passthrough_helpers()
	_test_transparent_environment()
	await _test_staging()
	await _test_room()
	Bench.finish(get_tree(), "mixed_reality", _failures)


# 1. GXDKPassthrough with fake interfaces.
func _test_passthrough_helpers() -> void:
	var viewport := SubViewport.new()
	add_child(viewport)

	if GXDKPassthrough.is_supported(null) or GXDKPassthrough.set_enabled(null, viewport, true):
		_failures.append("passthrough: supported without an interface")

	var fake := FakeXRInterface.new()
	fake.initialized = false
	if GXDKPassthrough.is_supported(fake):
		_failures.append("passthrough: supported with the interface not initialized")

	fake.initialized = true
	fake.modes = [XRInterface.XR_ENV_BLEND_MODE_OPAQUE]
	if GXDKPassthrough.is_supported(fake) or GXDKPassthrough.set_enabled(fake, viewport, true):
		_failures.append("passthrough: supported with an opaque only interface")
	if viewport.transparent_bg:
		_failures.append("passthrough: the viewport went transparent without passthrough")

	fake.modes = [XRInterface.XR_ENV_BLEND_MODE_OPAQUE, XRInterface.XR_ENV_BLEND_MODE_ADDITIVE,
		XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND]
	if GXDKPassthrough.get_passthrough_blend_mode(fake) != XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND:
		_failures.append("passthrough: alpha blend is not preferred")
	if not GXDKPassthrough.set_enabled(fake, viewport, true):
		_failures.append("passthrough: it does not turn on with alpha blend")
	if fake.blend_mode != XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND or not viewport.transparent_bg:
		_failures.append("passthrough on: blend mode %d, transparent %s" % [
			fake.blend_mode, viewport.transparent_bg])
	if GXDKPassthrough.set_enabled(fake, viewport, false):
		_failures.append("passthrough: set_enabled(false) returns true")
	if fake.blend_mode != XRInterface.XR_ENV_BLEND_MODE_OPAQUE or viewport.transparent_bg:
		_failures.append("passthrough off: blend mode %d, transparent %s" % [
			fake.blend_mode, viewport.transparent_bg])

	fake.modes = [XRInterface.XR_ENV_BLEND_MODE_ADDITIVE]
	if GXDKPassthrough.get_passthrough_blend_mode(fake) != XRInterface.XR_ENV_BLEND_MODE_ADDITIVE:
		_failures.append("passthrough: additive is not used when it is the only one")
	print("Passthrough helpers: alpha blend preferred, additive as fallback, opaque only refused")
	viewport.queue_free()


func _test_transparent_environment() -> void:
	var sky_environment := Environment.new()
	sky_environment.background_mode = Environment.BG_SKY
	sky_environment.sky = Sky.new()
	var copy := GXDKPassthrough.make_transparent_environment(sky_environment)
	if copy == sky_environment or sky_environment.background_mode != Environment.BG_SKY:
		_failures.append("transparent environment: the original was changed")
	if not _is_transparent(copy):
		_failures.append("transparent environment: the copy is not transparent")
	if copy.ambient_light_source != Environment.AMBIENT_SOURCE_SKY \
			or copy.reflected_light_source != Environment.REFLECTION_SOURCE_SKY:
		_failures.append("transparent environment: the sky no longer lights the scene")
	if not _is_transparent(GXDKPassthrough.make_transparent_environment(null)):
		_failures.append("transparent environment: no new environment for null")


# 2. The staging's passthrough option.
func _test_staging() -> void:
	var root_viewport := get_viewport()
	_staging = (load(STAGING_SCENE) as PackedScene).instantiate()
	_staging.main_scene = STAGE_SCENE
	_staging.start_in_passthrough = true
	add_child(_staging)
	var start_xr : GXDKStartXR = _staging.get_node("StartXR")
	start_xr.passthrough_changed.connect(func(enabled: bool): _passthrough_signals.append(enabled))
	var camera : XRCamera3D = _staging.get_node("Player/XROrigin3D/XRCamera3D")
	var camera_environment := camera.environment
	await get_tree().process_frame
	await _wait_scene_change("first load")

	# Without an interface that supports it (OpenXR is off), nothing changes.
	if start_xr.is_passthrough_active() or _staging.is_passthrough_active():
		_failures.append("staging: passthrough on without support")
	if not _passthrough_signals.is_empty() or root_viewport.transparent_bg:
		_failures.append("staging: passthrough changed without support")
	if camera.environment != camera_environment:
		_failures.append("staging: the camera environment changed without passthrough")

	# With the fake interface, turning it on at runtime.
	var fake := FakeXRInterface.new()
	start_xr._xr_interface = fake
	if not start_xr.is_passthrough_supported():
		_failures.append("staging: the fake interface is not supported")
	var world_environment := WorldEnvironment.new()
	world_environment.environment = Environment.new()
	var stage_environment := world_environment.environment
	_staging._current_scene.add_child(world_environment)
	_staging.start_in_passthrough = false
	_staging.start_in_passthrough = true
	if _passthrough_signals != [true] or not _staging.is_passthrough_active():
		_failures.append("staging on: signals %s" % [_passthrough_signals])
	if fake.blend_mode != XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND \
			or not root_viewport.transparent_bg:
		_failures.append("staging on: blend mode %d, transparent %s" % [
			fake.blend_mode, root_viewport.transparent_bg])
	if camera.environment == camera_environment or not _is_transparent(camera.environment):
		_failures.append("staging on: the loading screen camera keeps an opaque environment")
	if world_environment.environment == stage_environment \
			or not _is_transparent(world_environment.environment):
		_failures.append("staging on: the stage's WorldEnvironment keeps an opaque environment")

	# Turning it off puts everything back.
	_staging.start_in_passthrough = false
	if _passthrough_signals != [true, false] or _staging.is_passthrough_active():
		_failures.append("staging off: signals %s" % [_passthrough_signals])
	if fake.blend_mode != XRInterface.XR_ENV_BLEND_MODE_OPAQUE or root_viewport.transparent_bg:
		_failures.append("staging off: blend mode %d, transparent %s" % [
			fake.blend_mode, root_viewport.transparent_bg])
	if camera.environment != camera_environment or world_environment.environment != stage_environment:
		_failures.append("staging off: the original environments are not back")

	# A stage loaded with passthrough on gets a transparent environment.
	_staging.start_in_passthrough = true
	_staging.load_scene(STAGE_ENVIRONMENT_SCENE)
	await _wait_scene_change("stage with an environment")
	var loaded_environment : WorldEnvironment = _staging._current_scene.get_node("WorldEnvironment")
	if not _is_transparent(loaded_environment.environment):
		_failures.append("staging: the stage loaded in passthrough keeps an opaque environment")
	elif loaded_environment.environment.ambient_light_source != Environment.AMBIENT_SOURCE_SKY:
		_failures.append("staging: the loaded stage's sky no longer lights it")

	# Without transparent_environments_in_passthrough the originals come back.
	_staging.transparent_environments_in_passthrough = false
	if _is_transparent(loaded_environment.environment) or _is_transparent(camera.environment):
		_failures.append("staging: transparent environments with the option off")
	print("Staging: passthrough signals %s, environments swapped and restored" % [
		_passthrough_signals])

	_staging.start_in_passthrough = false
	_staging.queue_free()
	await get_tree().process_frame
	_staging = null
	root_viewport.transparent_bg = false


# 3. GXDKRoom with fake trackers.
func _test_room() -> void:
	var origin := XROrigin3D.new()
	origin.position = ORIGIN_POSITION
	add_child(origin)
	var room := GXDKRoom.new()
	room.plane_added.connect(func(p: GXDKRoomPlane): _room_events.append("+" + p.id))
	room.plane_updated.connect(func(p: GXDKRoomPlane): _room_events.append("~" + p.id))
	room.plane_removed.connect(func(p: GXDKRoomPlane): _room_events.append("-" + p.id))
	room.anchor_added.connect(func(a: GXDKRoomAnchor): _room_events.append("+a:" + a.id))
	room.anchor_removed.connect(func(a: GXDKRoomAnchor): _room_events.append("-a:" + a.id))
	room.room_mesh_changed.connect(func(_m: Mesh): _room_events.append("mesh"))

	# Planes registered before the room enters the tree, and one after.
	var up := Basis(Vector3.RIGHT, -PI / 2.0)
	var floor_tracker := _add_plane_tracker(&"/test/plane/floor", Transform3D(up, Vector3.ZERO),
		Vector2(4.0, 3.0), "Floor", 0)
	var wall_tracker := _add_plane_tracker(&"/test/plane/wall",
		Transform3D(Basis(), Vector3(0.0, 1.25, -1.5)), Vector2(4.0, 2.5), "Wall", 2)
	origin.add_child(room)
	if not room._get_configuration_warnings().is_empty():
		_failures.append("room: warnings under the XROrigin3D")
	var table_tracker := _add_plane_tracker(&"/test/plane/table",
		Transform3D(up, Vector3(0.5, 0.75, -0.5)), Vector2(1.0, 0.6), "Uncategorized", 0)
	table_tracker.plane_label = "Table"
	XRServer.tracker_updated.emit(table_tracker.name, table_tracker.type)

	if room.get_planes().size() != 3:
		_failures.append("room: %d planes found (3 expected)" % room.get_planes().size())
	var floor_plane := room.get_plane(&"/test/plane/floor")
	var wall_plane := room.get_plane(&"/test/plane/wall")
	var table_plane := room.get_plane(&"/test/plane/table")
	if not floor_plane or not wall_plane or not table_plane:
		_failures.append("room: a plane is missing")
		_cleanup_room(origin)
		return
	if floor_plane.label != "floor" or wall_plane.label != "wall" or table_plane.label != "table":
		_failures.append("room: labels %s, %s, %s" % [
			floor_plane.label, wall_plane.label, table_plane.label])
	if wall_plane.alignment != GXDKRoomPlane.Alignment.VERTICAL \
			or wall_plane.size != Vector2(4.0, 2.5):
		_failures.append("room: the wall's alignment or size")
	if room.get_planes(GXDKRoomPlane.LABEL_WALL) != [wall_plane]:
		_failures.append("room: get_planes(\"wall\")")
	if not floor_plane.get_normal().is_equal_approx(Vector3.UP):
		_failures.append("room: the floor's normal is %s" % floor_plane.get_normal())
	if absf(room.get_floor_height(-1.0)) > TOLERANCE:
		_failures.append("room: floor height %.3f" % room.get_floor_height(-1.0))
	var wall_global := room.get_plane_global_transform(wall_plane).origin
	if not wall_global.is_equal_approx(ORIGIN_POSITION + Vector3(0.0, 1.25, -1.5)):
		_failures.append("room: the wall's global position is %s" % wall_global)

	# A plane moving.
	_room_events.clear()
	_set_tracker_pose(table_tracker, Transform3D(up, Vector3(0.5, 0.8, -0.5)))
	if _room_events != ["~/test/plane/table"] \
			or absf(table_plane.transform.origin.y - 0.8) > TOLERANCE:
		_failures.append("room: moving the table gives %s, y %.3f" % [
			_room_events, table_plane.transform.origin.y])

	# Queries.
	var near_wall := ORIGIN_POSITION + Vector3(0.3, 1.0, -1.2)
	if room.get_nearest_plane(near_wall) != wall_plane:
		_failures.append("room: the nearest plane to the wall is not the wall")
	if room.get_nearest_plane(near_wall, GXDKRoomPlane.LABEL_TABLE) != table_plane:
		_failures.append("room: the nearest table is not the table")
	var distance := wall_plane.distance_to(Vector3(0.3, 1.0, -1.2))
	if absf(distance - 0.3) > TOLERANCE:
		_failures.append("room: distance to the wall %.3f" % distance)
	if not wall_plane.contains_point(Vector3(1.9, 2.4, 0.0)) \
			or wall_plane.contains_point(Vector3(2.1, 1.0, 0.0)):
		_failures.append("room: contains_point on the wall")

	# Colliders and debug meshes.
	room.create_colliders = true
	room.show_planes = true
	await _physics_frames()
	var wall_hit := _ray(Vector3(0.0, 1.0, 0.0), Vector3(0.0, 1.0, -3.0))
	var floor_hit := _ray(Vector3(-1.0, 1.0, 0.5), Vector3(-1.0, -1.0, 0.5))
	if wall_hit.is_empty() or absf(wall_hit.position.z - (ORIGIN_POSITION.z - 1.5)) > TOLERANCE:
		_failures.append("room colliders: the wall hit is %s" % [wall_hit.get("position")])
	if floor_hit.is_empty() or absf(floor_hit.position.y) > TOLERANCE:
		_failures.append("room colliders: the floor hit is %s" % [floor_hit.get("position")])
	var debug_meshes := room.find_children("Debug", "MeshInstance3D", true, false).size()
	if debug_meshes != 3:
		_failures.append("room: %d debug meshes (3 expected)" % debug_meshes)
	print("Room colliders: wall hit at %s, floor hit at %s" % [
		wall_hit.get("position"), floor_hit.get("position")])

	# A plane lost, and a marker that is not a plane.
	_room_events.clear()
	XRServer.remove_tracker(wall_tracker)
	_trackers.erase(wall_tracker)
	var marker := OpenXRMarkerTracker.new()
	marker.name = &"/test/marker"
	marker.bounds_size = Vector2(0.1, 0.1)
	_register(marker)
	if _room_events != ["-/test/plane/wall"] or room.get_planes().size() != 2 \
			or room.get_anchors().size() != 0:
		_failures.append("room: removing the wall and adding a marker gives %s" % [_room_events])
	await _physics_frames()
	if not _ray(Vector3(0.0, 1.0, 0.0), Vector3(0.0, 1.0, -3.0)).is_empty():
		_failures.append("room colliders: the lost wall still collides")

	# Planes and the room mesh from the game.
	_room_events.clear()
	var game_size := Vector2(2.0, 2.0)
	room.add_plane(&"game_wall", Transform3D(Basis(), Vector3(0.0, 1.0, -2.0)), game_size, "Wall")
	room.add_plane(&"game_wall", Transform3D(Basis(), Vector3(0.0, 1.0, -2.5)), game_size, "Wall")
	var box := BoxMesh.new()
	box.size = Vector3(0.4, 0.4, 0.4)
	room.set_room_mesh(box, Transform3D(Basis(), Vector3(1.0, 0.2, 0.0)))
	if _room_events != ["+game_wall", "~game_wall", "mesh"] or room.get_room_mesh() != box:
		_failures.append("room: game planes and mesh give %s" % [_room_events])
	await _physics_frames()
	var mesh_hit := _ray(Vector3(1.0, 1.0, 0.0), Vector3(1.0, -1.0, 0.0))
	if mesh_hit.is_empty() or absf(mesh_hit.position.y - 0.4) > TOLERANCE:
		_failures.append("room colliders: the room mesh hit is %s" % [mesh_hit.get("position")])
	room.create_colliders = false
	await _physics_frames()
	if not _ray(Vector3(-1.0, 1.0, 0.5), Vector3(-1.0, -1.0, 0.5)).is_empty():
		_failures.append("room colliders: still colliding with create_colliders off")

	# Anchors: tracked by the runtime, and local ones (no runtime support here).
	_room_events.clear()
	var anchor_tracker := OpenXRAnchorTracker.new()
	anchor_tracker.name = &"/test/anchor"
	anchor_tracker.uuid = "6a1b2c3d000040008000000000000001"
	_set_tracker_pose(anchor_tracker, Transform3D(Basis(), Vector3(1.0, 1.0, 1.0)))
	_register(anchor_tracker)
	var tracked := room.get_anchor(&"/test/anchor")
	if not tracked or tracked.is_local() or not tracked.persistent \
			or tracked.uuid != anchor_tracker.uuid:
		_failures.append("room: the tracked anchor is wrong")
	if room.is_spatial_anchor_supported():
		_failures.append("room: spatial anchors supported without a runtime")
	var wanted := Transform3D(Basis(Vector3.UP, 0.5), ORIGIN_POSITION + Vector3(0.0, 1.0, -1.0))
	var local := room.create_anchor(wanted)
	if not local or not local.is_local() or local.id != &"gxdk_anchor_1":
		_failures.append("room: the local anchor is wrong")
	elif not room.get_anchor_global_transform(local).is_equal_approx(wanted):
		_failures.append("room: the local anchor is at %s" % room.get_anchor_global_transform(local))
	if not room.remove_anchor(&"gxdk_anchor_1") or room.get_anchors().size() != 1:
		_failures.append("room: removing the local anchor")
	if _room_events != ["+a:/test/anchor", "+a:gxdk_anchor_1", "-a:gxdk_anchor_1"]:
		_failures.append("room: anchor events %s" % [_room_events])

	# Leaving the tree drops what came from trackers; entering again finds it.
	origin.remove_child(room)
	if room.get_planes().size() != 1 or room.get_anchors().size() != 0:
		_failures.append("room out of the tree: %d planes, %d anchors" % [
			room.get_planes().size(), room.get_anchors().size()])
	origin.add_child(room)
	if room.get_planes().size() != 3 or room.get_anchors().size() != 1:
		_failures.append("room back in the tree: %d planes, %d anchors" % [
			room.get_planes().size(), room.get_anchors().size()])

	# The warning outside an XROrigin3D.
	var loose := GXDKRoom.new()
	add_child(loose)
	if loose._get_configuration_warnings().is_empty():
		_failures.append("room: no warning outside an XROrigin3D")
	loose.queue_free()
	print("Room: %d planes, %d anchors, floor at %.3f m" % [
		room.get_planes().size(), room.get_anchors().size(), room.get_floor_height()])
	_cleanup_room(origin)


func _add_plane_tracker(tracker_name: StringName, pose: Transform3D, size: Vector2,
		label: String, alignment: int) -> OpenXRPlaneTracker:
	var tracker := OpenXRPlaneTracker.new()
	tracker.name = tracker_name
	tracker.bounds_size = size
	tracker.plane_label = label
	tracker.plane_alignment = alignment
	_set_tracker_pose(tracker, pose)
	_register(tracker)
	return tracker


func _register(tracker: XRPositionalTracker) -> void:
	_trackers.append(tracker)
	XRServer.add_tracker(tracker)


func _set_tracker_pose(tracker: XRPositionalTracker, pose: Transform3D) -> void:
	tracker.set_pose(&"default", pose, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)


func _cleanup_room(origin: XROrigin3D) -> void:
	for tracker in _trackers:
		XRServer.remove_tracker(tracker)
	_trackers.clear()
	origin.queue_free()


# Casts a ray between two points given relative to the XROrigin3D's position.
func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(
		ORIGIN_POSITION + from, ORIGIN_POSITION + to, GXDKPhysicsLayers.WORLD)
	return get_world_3d().direct_space_state.intersect_ray(query)


func _physics_frames() -> void:
	for i in 3:
		await get_tree().physics_frame


func _is_transparent(environment: Environment) -> bool:
	return environment != null and environment.background_mode == Environment.BG_COLOR \
		and environment.background_color.a == 0.0


# Waits for the current scene change to finish, pressing "continue" if it asks for it.
func _wait_scene_change(what: String) -> void:
	var start := Time.get_ticks_msec()
	await get_tree().process_frame
	while _staging._is_loading:
		var screen : GXDKLoadingScreen = _staging.get_node("LoadingScreen")
		if screen.enable_press_to_continue and screen._hold_button.enabled:
			screen._on_hold_button_pressed()
		if Time.get_ticks_msec() - start > TIMEOUT_MSEC:
			_failures.append("%s: the scene change does not finish" % what)
			return
		await get_tree().process_frame
