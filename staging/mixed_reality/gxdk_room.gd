#-------------------------------------------------------------------------------
# gxdk_room.gd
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

@tool
class_name GXDKRoom
extends Node3D


## GXDK room: the planes, mesh and spatial anchors of the real room
##
## Collects what the XR runtime knows about the player's real room, for mixed
## reality: the flat surfaces ([GXDKRoomPlane]: floor, walls, ceiling, tables),
## an optional mesh of the whole room, and the spatial anchors
## ([GXDKRoomAnchor]). Place it as a child of the [XROrigin3D], at its origin:
## its space is then the tracking space, the one the runtime reports in.
## [br][br]
## With [member use_xr_trackers] it mirrors the plane and anchor trackers that
## Godot's OpenXR spatial entities register in the [XRServer] (project settings
## [code]xr/openxr/extensions/spatial_entity/*[/code], with the built-in plane
## and anchor detection). It does not depend on any vendor plugin: a game that
## gets the room from elsewhere (a vendor plugin's scene manager, a saved room,
## a test) feeds it with [method add_plane], [method set_room_mesh] and
## [method add_anchor].
## [br][br]
## With [member create_colliders] every plane (and the room mesh) gets a static
## collider, so balls bounce off the real walls and things rest on the real
## table; [member show_planes] draws them to debug.


## Emitted when a plane is found or added.
signal plane_added(plane : GXDKRoomPlane)

## Emitted when a plane moves, grows or changes its label.
signal plane_updated(plane : GXDKRoomPlane)

## Emitted when a plane is lost or removed.
signal plane_removed(plane : GXDKRoomPlane)

## Emitted when the mesh of the whole room changes (it may be null).
signal room_mesh_changed(mesh : Mesh)

## Emitted when an anchor is created, found or added.
signal anchor_added(anchor : GXDKRoomAnchor)

## Emitted when an anchor moves or gets its UUID.
signal anchor_updated(anchor : GXDKRoomAnchor)

## Emitted when an anchor is lost or removed.
signal anchor_removed(anchor : GXDKRoomAnchor)


## Name of the engine singleton that creates OpenXR spatial anchors.
const ANCHOR_CAPABILITY := "OpenXRSpatialAnchorCapability"


#region Export variables
## If true, the plane and anchor trackers of the [XRServer] (OpenXR spatial
## entities) are mirrored as planes and anchors.
@export var use_xr_trackers : bool = true:
	set(value):
		use_xr_trackers = value
		if is_inside_tree() and not Engine.is_editor_hint():
			_connect_xr_server(value)

## If true, every plane and the room mesh get a static collider.
@export var create_colliders : bool = false:
	set(value):
		create_colliders = value
		_rebuild_nodes()

## Physics layers of the colliders. By default the static world
## ([constant GXDKPhysicsLayers.WORLD]), which the player body collides with.
@export_flags_3d_physics var collision_layer : int = GXDKPhysicsLayers.WORLD:
	set(value):
		collision_layer = value
		_rebuild_nodes()

## Thickness of a plane's collider, behind its face, in metres.
@export_range(0.001, 1.0, 0.001, "or_greater", "suffix:m")
var collider_thickness : float = 0.05:
	set(value):
		collider_thickness = value
		_rebuild_nodes()

## If true, the planes are drawn as translucent boxes (to debug).
@export var show_planes : bool = false:
	set(value):
		show_planes = value
		_rebuild_nodes()

## If true, [method create_anchor] asks the runtime to keep new anchors between
## sessions, when it supports it.
@export var persist_anchors : bool = true
#endregion


#region Private variables
# Planes by id
var _planes : Dictionary[StringName, GXDKRoomPlane] = {}

# Anchors by id
var _anchors : Dictionary[StringName, GXDKRoomAnchor] = {}

# Nodes (colliders, debug meshes) by plane id
var _plane_nodes : Dictionary[StringName, Node3D] = {}

# Mesh of the whole room and its transform
var _room_mesh : Mesh
var _room_mesh_transform : Transform3D = Transform3D()
var _room_mesh_node : Node3D

# Counter of local anchor names
var _local_anchor_count : int = 0
#endregion


#region Public functions
## Returns the planes, all of them or those with [param label]
## (see [constant GXDKRoomPlane.LABEL_FLOOR] and the other labels).
func get_planes(label : String = "") -> Array[GXDKRoomPlane]:
	var result : Array[GXDKRoomPlane] = []
	for plane : GXDKRoomPlane in _planes.values():
		if label.is_empty() or plane.label == label:
			result.append(plane)
	return result


## Returns the plane called [param id], or null.
func get_plane(id : StringName) -> GXDKRoomPlane:
	return _planes.get(id)


## Returns the global transform of [param plane].
func get_plane_global_transform(plane : GXDKRoomPlane) -> Transform3D:
	return global_transform * plane.transform


## Returns the plane whose rectangle is closest to [param global_point], among
## all of them or those with [param label], or null if there are none.
func get_nearest_plane(global_point : Vector3, label : String = "") -> GXDKRoomPlane:
	var point := global_transform.affine_inverse() * global_point
	var best : GXDKRoomPlane = null
	var best_distance := INF
	for plane in get_planes(label):
		var distance := point.distance_to(plane.get_closest_point(point))
		if distance < best_distance:
			best = plane
			best_distance = distance
	return best


## Returns the height of the real floor in the room's space: the lowest plane
## labelled [constant GXDKRoomPlane.LABEL_FLOOR], else the lowest one facing
## up, else [param default].
func get_floor_height(default : float = 0.0) -> float:
	var floors := get_planes(GXDKRoomPlane.LABEL_FLOOR)
	if floors.is_empty():
		for plane : GXDKRoomPlane in _planes.values():
			if plane.alignment == GXDKRoomPlane.Alignment.HORIZONTAL_UP:
				floors.append(plane)
	if floors.is_empty():
		return default
	var height := INF
	for plane in floors:
		height = minf(height, plane.transform.origin.y)
	return height


## Adds the plane [param id], or updates it if it exists, with its
## [param plane_transform] in the room's space (the plane is its X-Y plane),
## its [param size] and its [param label]. For games that get the room from a
## source other than the [XRServer] trackers. Returns the plane.
func add_plane(
		id : StringName,
		plane_transform : Transform3D,
		size : Vector2,
		label : String = GXDKRoomPlane.LABEL_OTHER,
		alignment : GXDKRoomPlane.Alignment = GXDKRoomPlane.Alignment.ARBITRARY,
		mesh : Mesh = null) -> GXDKRoomPlane:
	var plane : GXDKRoomPlane = _planes.get(id)
	var is_new := plane == null
	if is_new:
		plane = GXDKRoomPlane.new()
		plane.id = id
	plane.transform = plane_transform
	plane.size = size
	plane.label = GXDKRoomPlane.normalize_label(label)
	plane.alignment = alignment
	plane.mesh = mesh
	_store_plane(plane, is_new)
	return plane


## Removes the plane [param id]. Returns false if there was none.
func remove_plane(id : StringName) -> bool:
	var plane : GXDKRoomPlane = _planes.get(id)
	if not plane:
		return false
	_planes.erase(id)
	if plane.tracker:
		_disconnect_tracker(plane.tracker)
	_free_plane_node(id)
	plane_removed.emit(plane)
	return true


## Sets the mesh of the whole room (null to remove it), placed at
## [param mesh_transform] in the room's space. With [member create_colliders]
## it gets a trimesh collider.
func set_room_mesh(mesh : Mesh, mesh_transform : Transform3D = Transform3D()) -> void:
	_room_mesh = mesh
	_room_mesh_transform = mesh_transform
	_rebuild_room_mesh_node()
	room_mesh_changed.emit(mesh)


## Returns the mesh of the whole room, or null.
func get_room_mesh() -> Mesh:
	return _room_mesh


## Returns the anchors.
func get_anchors() -> Array[GXDKRoomAnchor]:
	var result : Array[GXDKRoomAnchor] = []
	result.assign(_anchors.values())
	return result


## Returns the anchor called [param id], or null.
func get_anchor(id : StringName) -> GXDKRoomAnchor:
	return _anchors.get(id)


## Returns the global transform of [param anchor].
func get_anchor_global_transform(anchor : GXDKRoomAnchor) -> Transform3D:
	return global_transform * anchor.transform


## Returns true if the runtime can create spatial anchors (OpenXR spatial
## anchors running). Without it [method create_anchor] creates local anchors.
func is_spatial_anchor_supported() -> bool:
	return _get_anchor_capability() != null


## Creates an anchor at [param anchor_global_transform]. With runtime support
## it is a real spatial anchor, kept between sessions if [param persist]; if
## not, a local anchor. Returns the anchor ([signal anchor_added] is emitted).
func create_anchor(
		anchor_global_transform : Transform3D,
		persist : bool = persist_anchors) -> GXDKRoomAnchor:
	var local_transform := global_transform.affine_inverse() * anchor_global_transform
	var capability := _get_anchor_capability() if use_xr_trackers else null
	if capability:
		var tracker : XRPositionalTracker = capability.call(
				"create_new_anchor", _to_tracking(local_transform))
		if tracker:
			var anchor := _track_anchor(tracker)
			if persist and capability.call("is_spatial_persistence_supported"):
				capability.call("persist_anchor", tracker)
				anchor.persistent = true
			return anchor
		push_warning("GXDKRoom: the runtime did not create the anchor, using a local one")

	_local_anchor_count += 1
	return add_anchor(StringName("gxdk_anchor_%d" % _local_anchor_count), local_transform)


## Adds the anchor [param id], or updates it if it exists, at
## [param anchor_transform] in the room's space. For games that get anchors from
## a source other than the [XRServer] trackers. Returns the anchor.
func add_anchor(
		id : StringName,
		anchor_transform : Transform3D,
		uuid : String = "") -> GXDKRoomAnchor:
	var anchor : GXDKRoomAnchor = _anchors.get(id)
	var is_new := anchor == null
	if is_new:
		anchor = GXDKRoomAnchor.new()
		anchor.id = id
	anchor.transform = anchor_transform
	if not uuid.is_empty():
		anchor.uuid = uuid
	_anchors[id] = anchor
	if is_new:
		anchor_added.emit(anchor)
	else:
		anchor_updated.emit(anchor)
	return anchor


## Removes the anchor [param id]; a real spatial anchor is also removed from the
## runtime (and from its persistent storage if it was persisted). Returns false
## if there was none.
func remove_anchor(id : StringName) -> bool:
	var anchor : GXDKRoomAnchor = _anchors.get(id)
	if not anchor:
		return false
	_anchors.erase(id)
	if anchor.tracker:
		_disconnect_tracker(anchor.tracker)
		var capability := _get_anchor_capability()
		if capability and anchor.tracker.is_class("OpenXRAnchorTracker"):
			if anchor.persistent:
				capability.call("unpersist_anchor", anchor.tracker)
			capability.call("remove_anchor", anchor.tracker)
	anchor_removed.emit(anchor)
	return true


## Removes every plane, anchor and the room mesh, emitting their signals.
## Anchors are only forgotten, not removed from the runtime.
func clear() -> void:
	for id : StringName in _planes.keys():
		remove_plane(id)
	for id : StringName in _anchors.keys():
		var anchor : GXDKRoomAnchor = _anchors[id]
		_anchors.erase(id)
		if anchor.tracker:
			_disconnect_tracker(anchor.tracker)
		anchor_removed.emit(anchor)
	if _room_mesh:
		set_room_mesh(null)
#endregion


#region Private functions
func _enter_tree() -> void:
	if not Engine.is_editor_hint() and use_xr_trackers:
		_connect_xr_server(true)


func _exit_tree() -> void:
	if not Engine.is_editor_hint():
		_connect_xr_server(false)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()

	if not get_parent() is XROrigin3D:
		warnings.append("The room should be a child of the XROrigin3D, at its origin")

	return warnings


# Connects or disconnects the XRServer's tracker signals. On connecting, it also
# adopts the trackers already registered; on disconnecting, it drops the
# planes and anchors that came from trackers (without signals: the node is
# leaving the tree or stopping to listen).
func _connect_xr_server(enable : bool) -> void:
	if enable:
		if not XRServer.tracker_added.is_connected(_on_tracker_added):
			XRServer.tracker_added.connect(_on_tracker_added)
			XRServer.tracker_updated.connect(_on_tracker_added)
			XRServer.tracker_removed.connect(_on_tracker_removed)
		var trackers : Dictionary = XRServer.get_trackers(XRServer.TRACKER_ANCHOR)
		for tracker_name in trackers:
			_track(trackers[tracker_name])
		return

	if XRServer.tracker_added.is_connected(_on_tracker_added):
		XRServer.tracker_added.disconnect(_on_tracker_added)
		XRServer.tracker_updated.disconnect(_on_tracker_added)
		XRServer.tracker_removed.disconnect(_on_tracker_removed)
	for id : StringName in _planes.keys():
		var plane : GXDKRoomPlane = _planes[id]
		if plane.tracker:
			_disconnect_tracker(plane.tracker)
			_planes.erase(id)
			_free_plane_node(id)
	for id : StringName in _anchors.keys():
		var anchor : GXDKRoomAnchor = _anchors[id]
		if anchor.tracker:
			_disconnect_tracker(anchor.tracker)
			_anchors.erase(id)


func _on_tracker_added(tracker_name : StringName, type : int) -> void:
	if type == XRServer.TRACKER_ANCHOR:
		_track(XRServer.get_tracker(tracker_name))


func _on_tracker_removed(tracker_name : StringName, type : int) -> void:
	if type != XRServer.TRACKER_ANCHOR:
		return
	var plane : GXDKRoomPlane = _planes.get(tracker_name)
	if plane and plane.tracker:
		remove_plane(tracker_name)
	var anchor : GXDKRoomAnchor = _anchors.get(tracker_name)
	if anchor and anchor.tracker:
		_anchors.erase(tracker_name)
		_disconnect_tracker(anchor.tracker)
		anchor_removed.emit(anchor)


# Mirrors an anchor-type tracker: a plane if it has plane properties, an anchor
# if it is an OpenXR anchor. Markers and other trackers are ignored.
func _track(tracker : XRPositionalTracker) -> void:
	if not tracker:
		return
	if "bounds_size" in tracker and "plane_label" in tracker:
		_track_plane(tracker)
	elif tracker.is_class("OpenXRAnchorTracker"):
		_track_anchor(tracker)


func _track_plane(tracker : XRPositionalTracker) -> GXDKRoomPlane:
	var plane : GXDKRoomPlane = _planes.get(tracker.name)
	var is_new := plane == null
	if is_new:
		plane = GXDKRoomPlane.new()
		plane.id = tracker.name
		plane.tracker = tracker
		tracker.pose_changed.connect(_on_plane_pose_changed.bind(tracker))
		if tracker.has_signal("mesh_changed"):
			tracker.connect("mesh_changed", _on_plane_mesh_changed.bind(tracker))
	_read_plane(plane, tracker)
	_store_plane(plane, is_new)
	return plane


func _read_plane(plane : GXDKRoomPlane, tracker : XRPositionalTracker) -> void:
	plane.transform = _from_tracking(_tracker_transform(tracker))
	plane.size = tracker.get("bounds_size")
	plane.label = GXDKRoomPlane.normalize_label(str(tracker.get("plane_label")))
	var alignment : int = tracker.get("plane_alignment") if "plane_alignment" in tracker else 3
	plane.alignment = clampi(alignment, 0, 3) as GXDKRoomPlane.Alignment
	if tracker.has_method("get_mesh"):
		plane.mesh = tracker.call("get_mesh")
		plane.mesh_offset = tracker.call("get_mesh_offset")


func _track_anchor(tracker : XRPositionalTracker) -> GXDKRoomAnchor:
	var anchor : GXDKRoomAnchor = _anchors.get(tracker.name)
	var is_new := anchor == null
	if is_new:
		anchor = GXDKRoomAnchor.new()
		anchor.id = tracker.name
		anchor.tracker = tracker
		tracker.pose_changed.connect(_on_anchor_pose_changed.bind(tracker))
		if tracker.has_signal("uuid_changed"):
			tracker.connect("uuid_changed", _on_anchor_pose_changed.bind(null, tracker))
	anchor.transform = _from_tracking(_tracker_transform(tracker))
	var uuid = tracker.get("uuid")
	if uuid:
		anchor.uuid = str(uuid)
		anchor.persistent = true
	_anchors[anchor.id] = anchor
	if is_new:
		anchor_added.emit(anchor)
	else:
		anchor_updated.emit(anchor)
	return anchor


func _disconnect_tracker(tracker : XRPositionalTracker) -> void:
	for signal_name : StringName in [&"pose_changed", &"mesh_changed", &"uuid_changed"]:
		if not tracker.has_signal(signal_name):
			continue
		for connection : Dictionary in tracker.get_signal_connection_list(signal_name):
			var callable : Callable = connection["callable"]
			if callable.get_object() == self:
				tracker.disconnect(signal_name, callable)


func _on_plane_pose_changed(_pose : XRPose, tracker : XRPositionalTracker) -> void:
	_track_plane(tracker)


func _on_plane_mesh_changed(tracker : XRPositionalTracker) -> void:
	_track_plane(tracker)


func _on_anchor_pose_changed(_pose : XRPose, tracker : XRPositionalTracker) -> void:
	_track_anchor(tracker)


func _store_plane(plane : GXDKRoomPlane, is_new : bool) -> void:
	_planes[plane.id] = plane
	_update_plane_node(plane)
	if is_new:
		plane_added.emit(plane)
	else:
		plane_updated.emit(plane)


# Pose of a tracker in the tracking space.
func _tracker_transform(tracker : XRPositionalTracker) -> Transform3D:
	var pose : XRPose = tracker.get_pose(&"default")
	return pose.get_adjusted_transform() if pose else Transform3D()


# From the tracking space (the XROrigin3D's) to the room's space.
func _from_tracking(tracking_transform : Transform3D) -> Transform3D:
	return transform.affine_inverse() * tracking_transform


# From the room's space to the tracking space.
func _to_tracking(room_transform : Transform3D) -> Transform3D:
	return transform * room_transform


func _get_anchor_capability() -> Object:
	if not Engine.has_singleton(ANCHOR_CAPABILITY):
		return null
	var capability : Object = Engine.get_singleton(ANCHOR_CAPABILITY)
	if capability and capability.call("is_spatial_anchor_supported"):
		return capability
	return null


# Creates or updates the collider and debug mesh of a plane.
func _update_plane_node(plane : GXDKRoomPlane) -> void:
	if not create_colliders and not show_planes:
		_free_plane_node(plane.id)
		return

	var holder : Node3D = _plane_nodes.get(plane.id)
	if not holder:
		holder = Node3D.new()
		holder.name = "Plane_" + String(plane.id).validate_node_name()
		add_child(holder, false, Node.INTERNAL_MODE_BACK)
		_plane_nodes[plane.id] = holder
	holder.transform = plane.get_shape_transform(collider_thickness)

	var body : StaticBody3D = holder.get_node_or_null("Collider")
	if create_colliders:
		if not body:
			body = StaticBody3D.new()
			body.name = "Collider"
			var collision := CollisionShape3D.new()
			collision.name = "Shape"
			body.add_child(collision)
			holder.add_child(body)
		body.collision_layer = collision_layer
		body.collision_mask = 0
		(body.get_node("Shape") as CollisionShape3D).shape = plane.get_shape(collider_thickness)
	elif body:
		body.free()

	var mesh_instance : MeshInstance3D = holder.get_node_or_null("Debug")
	if show_planes:
		if not mesh_instance:
			mesh_instance = MeshInstance3D.new()
			mesh_instance.name = "Debug"
			mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			holder.add_child(mesh_instance)
		var box := BoxMesh.new()
		box.size = plane.get_shape(collider_thickness).size
		box.material = _debug_material(plane.label)
		mesh_instance.mesh = box
	elif mesh_instance:
		mesh_instance.free()


func _free_plane_node(id : StringName) -> void:
	var holder : Node3D = _plane_nodes.get(id)
	_plane_nodes.erase(id)
	if is_instance_valid(holder):
		holder.queue_free()


# Rebuilds every plane's nodes and the room mesh's (when a setting changes).
func _rebuild_nodes() -> void:
	if not is_inside_tree():
		return
	for plane : GXDKRoomPlane in _planes.values():
		_update_plane_node(plane)
	_rebuild_room_mesh_node()


func _rebuild_room_mesh_node() -> void:
	if is_instance_valid(_room_mesh_node):
		_room_mesh_node.queue_free()
	_room_mesh_node = null
	if not _room_mesh or (not create_colliders and not show_planes):
		return

	_room_mesh_node = Node3D.new()
	_room_mesh_node.name = "RoomMesh"
	_room_mesh_node.transform = _room_mesh_transform
	add_child(_room_mesh_node, false, Node.INTERNAL_MODE_BACK)
	if create_colliders:
		var body := StaticBody3D.new()
		body.name = "Collider"
		body.collision_layer = collision_layer
		body.collision_mask = 0
		var collision := CollisionShape3D.new()
		collision.shape = _room_mesh.create_trimesh_shape()
		body.add_child(collision)
		_room_mesh_node.add_child(body)
	if show_planes:
		var mesh_instance := MeshInstance3D.new()
		mesh_instance.name = "Debug"
		mesh_instance.mesh = _room_mesh
		mesh_instance.material_override = _debug_material(GXDKRoomPlane.LABEL_OTHER)
		_room_mesh_node.add_child(mesh_instance)


func _debug_material(label : String) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	match label:
		GXDKRoomPlane.LABEL_FLOOR:
			material.albedo_color = Color(0.2, 0.8, 0.2, 0.3)
		GXDKRoomPlane.LABEL_WALL:
			material.albedo_color = Color(0.2, 0.4, 1.0, 0.3)
		GXDKRoomPlane.LABEL_CEILING:
			material.albedo_color = Color(0.8, 0.8, 0.8, 0.3)
		GXDKRoomPlane.LABEL_TABLE:
			material.albedo_color = Color(1.0, 0.6, 0.1, 0.3)
		_:
			material.albedo_color = Color(1.0, 0.2, 0.8, 0.3)
	return material
#endregion
