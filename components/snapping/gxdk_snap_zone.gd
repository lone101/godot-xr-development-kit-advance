#-------------------------------------------------------------------------------
# gxdk_snap_zone.gd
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

class_name GXDKSnapZone
extends Node3D

## GXDK Snap Zone Script
##
## Snap magnets are objects that will attempt to snap an object
## close to it by pulling on it like a magnet.
## The pulling force gets stronger the closer it gets.
## The assumption is that the pulled object will be pulled against
## another physics body related to the magnet.


#region Signals
signal captured(body)
signal released(body)
## GXDK Advance (P51): a hand grabbed the captured body of a zone that keeps it
## ([member grab_locked] or [member pull_release_distance]).
signal pull_started(body: PhysicsBody3D, pickup: GXDKPickup)
## GXDK Advance (P51): how far the hand has pulled the captured body, from 0 to 1 of
## [member pull_release_distance]. At 1 the body comes free into the hand ([signal released]).
## GXDK Advance (P52): with [member pull_hands_required] 2, the smaller pull of the two hands.
signal pull_progress(body: PhysicsBody3D, fraction: float)
## GXDK Advance (P51): the hand let go before the body came free; it stays captured.
## GXDK Advance (P52): emitted when the last hand lets go.
signal pull_stopped(body: PhysicsBody3D)
## GXDK Advance (P52): [param held] hands hold the captured body but it needs [param required]
## ([member pull_hands_required]): a hand grabbed it alone, the other one let go, or the lone hand
## pulled the whole [member pull_release_distance]. Not while [member grab_locked]. For a cue or a
## voice line ("it needs both hands").
signal pull_needs_more_hands(body: PhysicsBody3D, held: int, required: int)
#endregion

#region Export variables
# Is our snap zone enabled?
@export var enabled: bool = true:
	set(value):
		enabled = value

		if Engine.is_editor_hint():
			return

		set_physics_process(enabled)
		set_process(enabled and _captured_body)
		if not enabled:
			_clear_closest_body()
			release_captured_body()

## Radius within which we snap objects
@export var radius: float = 0.05:
	set(value):
		radius = value
		# GXDK Advance (P43): the shape's radius is set here, not every tick.
		if _detection_shape:
			_detection_shape.radius = value

## Optional, object to snap must be part of this group
@export var require_group: String

## Optional, object to snap must not belong to this group
@export var exclude_group: String

## Optional, snap point to snap must be part of this group
@export var require_snap_point_group: String

## Optional, snap point to snap must not belong to this group
@export var exclude_snap_point_group: String

## We only snap objects belonging to these physics layers
@export_flags_3d_physics var detection_mask: int = 1

## GXDK Advance (P21): body captured when the zone starts.
@export var initial_body: PhysicsBody3D

## GXDK Advance (P21): seconds during which a body that left the zone (taken out by the player
## or released) is neither pulled nor snapped again, so it can be removed without fighting the
## magnet. 0 snaps it again at once.
@export_range(0.0, 5.0, 0.05, "suffix:s") var recapture_delay: float = 0.0

## GXDK Advance (P21): show a ghost of the held object where it will snap, while it is in range.
@export var show_preview: bool = false

## GXDK Advance (P21): material of the ghost. Empty uses a translucent blue.
@export var preview_material: Material

## GXDK Advance (P51): a hand can grab the captured body, but it does not leave the zone (a welded
## panel, a nailed plank): the hand stays on it, the body stays still and the player does not
## climb it. Turn it off to let [member pull_release_distance] work.
@export var grab_locked: bool = false

## GXDK Advance (P51): metres a hand has to pull the captured body it grabbed before the zone lets
## it go, into that same hand. Letting go earlier leaves it captured. 0 releases it as soon as it
## is grabbed, as GXDK does (unless [member grab_locked]).
@export_range(0.0, 1.0, 0.005, "or_greater", "suffix:m") var pull_release_distance: float = 0.0

## GXDK Advance (P51): only the pull along this direction, in the zone's space, counts (for example
## the panel's outward normal, so pushing it into the wall does nothing). Zero counts the pull in
## any direction.
@export var pull_direction: Vector3 = Vector3.ZERO

## GXDK Advance (P51): metres the captured body gives way towards the pull before it comes free,
## growing with the pull (only when it is frozen in place, not held by a joint).
@export_range(0.0, 0.2, 0.005, "or_greater", "suffix:m") var pull_follow: float = 0.02

## GXDK Advance (P52): hands that have to hold the captured body for the pull to count: 1 (any
## hand, as before) or 2 (both, for a big piece). With 2 the pull counts from the moment the second
## hand grabs and is the smaller of the two hands' pulls; letting go with one hand puts it back to 0
## and the body back in its place, and a lone hand gets [signal pull_needs_more_hands]. Once free,
## both hands go on holding it. A zone that needs 2 keeps the body even with
## [member pull_release_distance] 0 (it comes free as soon as both hands hold it).
@export_range(1, 2) var pull_hands_required: int = 1
#endregion


#region Private variables
static var _snap_zones: Array[GXDKSnapZone]

# Object detection
var _detection_shape: SphereShape3D
var _detection_query: PhysicsShapeQueryParameters3D
var _detection_exclude : Array[RID]
# GXDK Advance (P43): reused result of the detection query (no Dictionary per tick).
var _detection_result := PhysicsGetRestInfoResult3D.new()

# Track which object is currently closest and can potentially be snapped
var _closest_body: PhysicsBody3D
var _closest_offset: Transform3D
static var _closest_lookup: Dictionary[PhysicsBody3D, GXDKSnapZone]

# Track object currently attached to our snap point
var _captured_body: PhysicsBody3D
var _captured_offset: Transform3D
var _captured_was_frozen: bool = false
# GXDK Advance (P45): the transform last written to the captured body and what it read back, so it
# is written again only when the zone (or the body) moved.
var _captured_target: Transform3D
var _captured_read_back: Transform3D
var _captured_synced: bool = false
var _joint: Generic6DOFJoint3D
static var _captured_lookup: Dictionary[PhysicsBody3D, GXDKSnapZone]

# GXDK Advance (P21): bodies waiting recapture_delay (body -> seconds left), and the preview.
var _recapture_wait: Dictionary = {}
var _preview: Node3D
var _preview_body: PhysicsBody3D
static var _default_preview_material: StandardMaterial3D
# GXDK Advance (P21): true while the captured body is the one initial_body placed.
var _initial_capture: bool = false
# GXDK Advance (P51): the hand pulling the captured body, its offset when the pull started, how
# far it has pulled (0-1) and how far the body gives way.
# GXDK Advance (P52): every hand holding it, in the order they grabbed it, each with its start; the
# first pull_hands_required of them pull.
var _pull_pickups: Array[GXDKPickup] = []
var _pull_starts: Array[Vector3] = []
var _pull_fraction: float = 0.0
var _pull_follow: Vector3
# GXDK Advance (P52): pull_needs_more_hands was emitted for the hands holding it now, the lone hand
# has pulled the whole distance since, and how many times it was emitted (GXDKCues follows it).
var _pull_short: bool = false
var _pull_tugged: bool = false
var _pull_needs_count: int = 0
#endregion


#region Public functions
## Find our GXDKSnapZone that has currently captured this object (if any)
static func captured_by(body: PhysicsBody3D) -> GXDKSnapZone:
	if _captured_lookup.has(body):
		return _captured_lookup[body]

	return null


static func closest_snap_zone(to: Vector3) -> GXDKSnapZone:
	var closest: GXDKSnapZone
	var dist_squared: float = 9999.9

	for snap_zone in _snap_zones:
		var new_dist_squared = (snap_zone.global_position - to).length_squared()
		if new_dist_squared < dist_squared:
			dist_squared = new_dist_squared
			closest = snap_zone

	return closest


## Find our GXDKSnapZone that has currently closest to and in snapping range of this object (if any)
static func closest_to(body: PhysicsBody3D) -> GXDKSnapZone:
	if _closest_lookup.has(body):
		return _closest_lookup[body]

	return null


## Return the closest offset (if applicable)
func get_closest_offset(global: bool = true):
	if global:
		return global_transform * _closest_offset
	else:
		return _closest_offset


# Return the node we've captured!
func get_captured_node() -> PhysicsBody3D:
	return _captured_body


## GXDK Advance (P21): the ghost shown where the held body will snap, or null while hidden.
func get_preview() -> Node3D:
	return _preview if _preview and _preview.visible else null


## GXDK Advance (P21): seconds left before [param body] can be snapped again (0 if none).
func get_recapture_wait(body: PhysicsBody3D) -> float:
	return _recapture_wait.get(body, 0.0)


## GXDK Advance (P21): true while the captured body is the one [member initial_body] placed at
## the start, not one snapped by the player (feedback such as [GXDKCues] skips it).
func is_initial_capture() -> bool:
	return _initial_capture and _captured_body != null


## GXDK Advance (P51): true if a hand that grabs the captured body does not take it out at once
## ([member grab_locked], [member pull_release_distance] or, P52, [member pull_hands_required]).
func keeps_grabbed_body() -> bool:
	return grab_locked or pull_release_distance > 0.0 or pull_hands_required > 1


## GXDK Advance (P51): the hand pulling the captured body (the first that grabbed it), or null.
func get_pull_pickup() -> GXDKPickup:
	# Untyped: a freed hand cannot be assigned to a typed variable.
	for pickup: Variant in _pull_pickups:
		if is_instance_valid(pickup):
			return pickup
	return null


## GXDK Advance (P52): the hands holding the captured body while the zone keeps it, in the order
## they grabbed it (the first [member pull_hands_required] pull).
func get_pull_pickups() -> Array[GXDKPickup]:
	var pickups: Array[GXDKPickup] = []
	# Untyped: a freed hand cannot be assigned to a typed variable.
	for pickup: Variant in _pull_pickups:
		if is_instance_valid(pickup):
			pickups.push_back(pickup)
	return pickups


## GXDK Advance (P51): how far the hand has pulled the captured body, from 0 to 1 of
## [member pull_release_distance] (0 while [member grab_locked] or not pulled).
func get_pull_fraction() -> float:
	return _pull_fraction


## Capture this node
func capture_node(body: PhysicsBody3D, offset: Transform3D = Transform3D()):
	if not enabled:
		return

	if _captured_body:
		if _captured_body == body:
			return
		release_captured_body()

	_clear_closest_body()

	_captured_body = body
	_captured_offset = offset
	_captured_was_frozen = _captured_body.freeze
	_captured_synced = false

	# Position
	_captured_body.global_transform = global_transform.orthonormalized() * _captured_offset

	# Add to our lookup cache
	_captured_lookup[_captured_body] = self

	var parent: Node = get_parent()

	if parent is PhysicsBody3D:
		_joint = Generic6DOFJoint3D.new()
		_joint.node_a = parent.get_path()
		_joint.node_b = _captured_body.get_path()
		add_child(_joint, false, Node.INTERNAL_MODE_BACK)
	else:
		_captured_body.freeze = true

	while parent:
		if parent is RigidBody3D:
			GXDK.add_collision_exception(parent, _captured_body)
		parent = parent.get_parent()

	set_process(true)

	# Let object know that we captured it
	if _captured_body.has_method("captured"):
		_captured_body.captured(self)

	captured.emit(_captured_body)

## Release our current captured node
func release_captured_body():
	if _joint:
		remove_child(_joint)
		_joint.queue_free()
		_joint = null

	if not _captured_body:
		return

	# GXDK Advance (P51): a pull ends with the release (the hand keeps the body).
	_clear_pull()
	_initial_capture = false
	_captured_lookup.erase(_captured_body)

	if not is_instance_valid(_captured_body):
		_captured_body = null
		return

	# GXDK Advance (P21): let it go before snapping it again.
	if recapture_delay > 0.0:
		_recapture_wait[_captured_body] = recapture_delay

	var parent: Node = get_parent()
	while parent:
		if parent is RigidBody3D:
			GXDK.remove_collision_exception(parent, _captured_body)
		parent = parent.get_parent()

	_captured_body.freeze = _captured_was_frozen
	var was_captured = _captured_body
	_captured_body = null

	set_process(false)

	# Let object know that we released it
	if was_captured.has_method("released"):
		was_captured.released(self)


	released.emit(was_captured)
#endregion


#region Private functions
func _clear_closest_body():
	if not _closest_body:
		return

	_closest_lookup.erase(_closest_body)
	_closest_body = null
	_closest_offset = Transform3D()
	_hide_preview()

	# print(self.name, "._clear_closest_body: ", _closest_lookup)


func _set_closest_body(body: PhysicsBody3D, offset: Transform3D):
	if _closest_body:
		if _closest_body == body:
			return
		_clear_closest_body()

	# body was the closest to another snap zone? then they're no longer the closest!
	if _closest_lookup.has(body):
		_closest_lookup[body]._clear_closest_body()

	_closest_body = body
	_closest_offset = offset
	_closest_lookup[body] = self

	# print(self.name, "._set_closest_body: ", _closest_lookup)


func _enter_tree():
	if Engine.is_editor_hint():
		return

	_snap_zones.push_back(self)

	_detection_exclude.clear()

	# Exclude any collision parents of our node
	var parent = get_parent()
	while parent:
		if parent is CollisionObject3D:
			_detection_exclude.push_back(parent.get_rid())
		parent = parent.get_parent()

	# GXDK Advance (P43): the exclusions only change here, so the query gets them here.
	if _detection_query:
		_detection_query.exclude = _detection_exclude


func _ready():
	if Engine.is_editor_hint():
		return

	# Create our detection shape
	_detection_shape = SphereShape3D.new()

	# Create our detection query
	_detection_query = PhysicsShapeQueryParameters3D.new()
	_detection_query.shape = _detection_shape
	# GXDK Advance (P43): radius and exclusions are set once, not every tick.
	_detection_shape.radius = radius
	_detection_query.exclude = _detection_exclude

	# GXDK Advance (P21): capture the initial body once everything is in the tree.
	if initial_body:
		_capture_initial_body.call_deferred()


func _exit_tree():
	if Engine.is_editor_hint():
		return

	_detection_exclude.clear()

	release_captured_body()
	_clear_closest_body()

	_snap_zones.erase(self)


func _physics_process(delta):
	if Engine.is_editor_hint():
		return

	if not enabled:
		_clear_closest_body()
		set_physics_process(false)
		return

	# JIC our captured object has been freed
	if _captured_body and not is_instance_valid(_captured_body):
		release_captured_body()

	# GXDK Advance (P21): count down the bodies that left.
	# GXDK Advance (P43): keys() only when there is something to count down.
	if not _recapture_wait.is_empty():
		for body: Variant in _recapture_wait.keys():
			_recapture_wait[body] -= delta
			if not is_instance_valid(body) or _recapture_wait[body] <= 0.0:
				_recapture_wait.erase(body)

	# We already have a captured object
	if _captured_body:
		# GXDK Advance (P51): the hand pulling it, or the body going back to its place.
		if not _pull_pickups.is_empty() or _pull_follow != Vector3.ZERO:
			_process_pull(delta)
		return

	var state : PhysicsDirectSpaceState3D = get_world_3d().direct_space_state

	# GXDK Advance (P43): radius and exclusions are already on the query; the result is reused.
	_detection_query.collision_mask = detection_mask
	_detection_query.transform = global_transform

	# TODO: We may want to exclude all GXDKCollisionHand objects
	# and possibly other objects as well.
	# We may want to add a static register/unregister exclude function.

	if not state.get_rest_info_into(_detection_query, _detection_result):
		_clear_closest_body()
		return
	var result := _detection_result

	var closest_body: PhysicsBody3D = instance_from_id(result.collider_id)
	if not closest_body:
		_clear_closest_body()
		return

	# We can only snap rigid bodies and physical bones
	if not closest_body is RigidBody3D and not closest_body is PhysicalBone3D:
		_clear_closest_body()
		return

	# We shouldn't snap the players hands
	if closest_body is GXDKCollisionHand:
		_clear_closest_body()
		return

	# Is closest body in the required group?
	if require_group and not closest_body.is_in_group(require_group):
		_clear_closest_body()
		return

	# Is closest body not in the excluded group?
	if exclude_group and closest_body.is_in_group(exclude_group):
		_clear_closest_body()
		return

	# Already captured
	if captured_by(closest_body):
		_clear_closest_body()
		return

	# GXDK Advance (P21): it just left, let it go.
	if _recapture_wait.has(closest_body):
		_clear_closest_body()
		return

	# Find closest point on body to attract
	var snap_point: GXDKSnapPoint
	var snap_dist_squared: float = 999999.99
	# GXDK Advance (P21): find_children() skips snap points without an owner (added by code).
	for child: GXDKSnapPoint in _get_snap_points(closest_body):
		var new_dist: float = (child.global_position - global_position).length_squared()
		if new_dist < snap_dist_squared:
			snap_dist_squared = new_dist
			snap_point = child

	var closest_point: Vector3
	var offset_transform: Transform3D
	if snap_point:
		closest_point = snap_point.global_position
		offset_transform = snap_point.transform

		# Is our snap point in the required group?
		if require_snap_point_group and not snap_point.is_in_group(require_snap_point_group):
			_clear_closest_body()
			return

		# Is our snap point not in the excluded group?
		if exclude_snap_point_group and snap_point.is_in_group(exclude_snap_point_group):
			_clear_closest_body()
			return
	else:
		# If we don't have a snap point, we can't require a snap point group. 
		if require_snap_point_group:
			_clear_closest_body()
			return

		# Calculate our offset based on our collision
		offset_transform.basis.y = -result.normal.normalized()
		offset_transform.basis.x = global_basis.z.cross(offset_transform.basis.y).normalized()
		offset_transform.basis.z = offset_transform.basis.x.cross(offset_transform.basis.y).normalized()

		closest_point = result.point
		offset_transform.origin = closest_point
		offset_transform = closest_body.global_transform.inverse() * offset_transform

	# Check if our we're the closest snap zone to our closest_body,
	# by distance (we may not have processed the others).
	if closest_snap_zone(closest_point) != self:
		_clear_closest_body()
		return

	# Currently picked up? We won't snap
	# GXDK Advance (P21): nor while a GXDKLongReach moves it; show the preview.
	if GXDKPickup.picked_up_by(closest_body) or GXDKLongReach.reached_by(closest_body):
		_set_closest_body(closest_body, offset_transform.inverse().orthonormalized())
		_update_preview()

		return

	capture_node(closest_body, offset_transform.inverse().orthonormalized())


func _process(_delta):
	if Engine.is_editor_hint():
		return

	if not enabled:
		set_process(false)
		return

	if not _captured_body:
		return
	if not is_instance_valid(_captured_body):
		release_captured_body()
		return

	# Handled through joint?
	if _joint:
		return

	# Just apply
	# GXDK Advance (P45): only when it changes, not every frame (it pushes the body to physics).
	var target: Transform3D = global_transform.orthonormalized() * _captured_offset
	# GXDK Advance (P51): giving way to the hand that pulls it.
	target.origin += _pull_follow
	if _captured_synced and target == _captured_target \
			and _captured_body.global_transform == _captured_read_back:
		return
	_captured_body.global_transform = target
	_captured_target = target
	_captured_read_back = _captured_body.global_transform
	_captured_synced = true


# GXDK Advance (P21): the GXDKSnapPoint children of [param body].
func _get_snap_points(body: Node) -> Array[GXDKSnapPoint]:
	var points: Array[GXDKSnapPoint] = []
	for child in body.get_children():
		if child is GXDKSnapPoint:
			points.push_back(child)
	return points


# GXDK Advance (P21): captures initial_body, by its snap point if it has one.
func _capture_initial_body() -> void:
	if not is_instance_valid(initial_body) or not enabled or _captured_body:
		return
	var offset := Transform3D()
	for child: GXDKSnapPoint in _get_snap_points(initial_body):
		if require_snap_point_group and not child.is_in_group(require_snap_point_group):
			continue
		if exclude_snap_point_group and child.is_in_group(exclude_snap_point_group):
			continue
		offset = child.transform.inverse().orthonormalized()
		break
	_initial_capture = true
	capture_node(initial_body, offset)
	_initial_capture = _captured_body == initial_body


# GXDK Advance (P21): shows the ghost of the closest (held) body where it will snap.
func _update_preview() -> void:
	if not show_preview or not is_instance_valid(_closest_body):
		_hide_preview()
		return
	if _preview_body != _closest_body:
		_build_preview(_closest_body)
	_preview.global_transform = global_transform.orthonormalized() * _closest_offset
	_preview.visible = true


func _build_preview(body: PhysicsBody3D) -> void:
	if not _preview:
		_preview = Node3D.new()
		_preview.name = "Preview"
		_preview.top_level = true
		add_child(_preview, false, Node.INTERNAL_MODE_BACK)
	for child in _preview.get_children():
		_preview.remove_child(child)
		child.queue_free()
	_preview_body = body
	var material := preview_material
	if not material:
		if not _default_preview_material:
			_default_preview_material = StandardMaterial3D.new()
			_default_preview_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_default_preview_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_default_preview_material.albedo_color = Color(0.4, 0.8, 1.0, 0.35)
		material = _default_preview_material
	var to_body := body.global_transform.affine_inverse()
	for mesh_instance in _preview_meshes(body):
		var ghost := MeshInstance3D.new()
		ghost.mesh = mesh_instance.mesh
		ghost.transform = to_body * mesh_instance.global_transform
		ghost.material_override = material
		ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_preview.add_child(ghost)


# The visible meshes of [param node], without going into other physics bodies.
func _preview_meshes(node: Node) -> Array[MeshInstance3D]:
	var meshes: Array[MeshInstance3D] = []
	for child in node.get_children():
		if child is MeshInstance3D and child.visible and child.mesh:
			meshes.push_back(child)
		if child is Node3D and not child is PhysicsBody3D:
			meshes.append_array(_preview_meshes(child))
	return meshes


func _hide_preview() -> void:
	if _preview:
		_preview.visible = false


# GXDK Advance (P51): GXDKPickup grabbed the captured body and this zone keeps it.
# GXDK Advance (P52): every hand is remembered; the first pull_hands_required pull, from the moment
# the last of them grabs.
func _pull_begin(pickup: GXDKPickup) -> void:
	if not _captured_body or _pull_pickups.has(pickup):
		return
	_pull_pickups.push_back(pickup)
	_pull_starts.push_back(_pull_offset(pickup))
	if _pull_pickups.size() <= pull_hands_required:
		_pull_restart()
	if _pull_pickups.size() == 1:
		pull_started.emit(_captured_body, pickup)


# GXDK Advance (P51): [param pickup] lets go of the captured body (before it came free).
func _pull_end(pickup: GXDKPickup) -> void:
	var index := _pull_pickups.find(pickup)
	if index < 0 or not _captured_body:
		return
	_pull_remove(index)


# GXDK Advance (P52): forgets the hand at [param index]. If it was pulling, the pull starts again
# from where the hands are (the other hand, or the one that takes its place).
func _pull_remove(index: int) -> void:
	_pull_pickups.remove_at(index)
	_pull_starts.remove_at(index)
	if _pull_pickups.is_empty():
		_pull_short = false
		_pull_tugged = false
		_set_pull_fraction(0.0)
		pull_stopped.emit(_captured_body)
	elif index < pull_hands_required:
		_pull_restart()


# GXDK Advance (P52): the pull counts again from where the hands are now.
func _pull_restart() -> void:
	for i in _pull_pickups.size():
		if is_instance_valid(_pull_pickups[i]):
			_pull_starts[i] = _pull_offset(_pull_pickups[i])
	_pull_tugged = false
	_set_pull_fraction(0.0)


# How far the controller of [param pickup] is from where it would hold the body in its place.
func _pull_offset(pickup: GXDKPickup) -> Vector3:
	var place: Transform3D = global_transform.orthonormalized() * _captured_offset
	return pickup.get_controller_target().origin - (place * pickup.get_grab_offset()).origin


# Measures the pull, releases the body when it is far enough and lets the body give way.
# GXDK Advance (P52): with every hand it needs; a lone hand is told it needs more.
func _process_pull(delta: float) -> void:
	# The hands that are gone without letting go (freed, or holding something else).
	for i in range(_pull_pickups.size() - 1, -1, -1):
		var pickup: Variant = _pull_pickups[i]
		if not is_instance_valid(pickup) or pickup.get_picked_up() != _captured_body:
			_pull_remove(i)
	var wanted := Vector3.ZERO
	var held: int = _pull_pickups.size()
	var pulling: int = mini(held, pull_hands_required)
	var tracked: bool = held > 0
	for i in pulling:
		if _pull_pickups[i].get_controller_target() == Transform3D():
			tracked = false
	if held == 0 or grab_locked:
		_pull_short = false
	if tracked:
		# The smallest pull of the hands that pull, and its direction.
		var amount: float = INF
		var direction := Vector3.ZERO
		var axis := Vector3.ZERO
		if pull_direction != Vector3.ZERO:
			axis = (global_basis.orthonormalized() * pull_direction).normalized()
		for i in pulling:
			var pull: Vector3 = _pull_offset(_pull_pickups[i]) - _pull_starts[i]
			if axis != Vector3.ZERO:
				amount = minf(amount, maxf(pull.dot(axis), 0.0))
			else:
				amount = minf(amount, pull.length())
				direction += pull.normalized()
		direction = axis if axis != Vector3.ZERO else direction.normalized()
		if grab_locked:
			_set_pull_fraction(0.0)
		elif held < pull_hands_required:
			# One hand on a piece that needs both: it does not move. Told when it grabs (or the other
			# hand lets go), and again each time it pulls the whole distance.
			var tug: float = maxf(pull_release_distance, 0.05)
			if not _pull_short or (amount >= tug and not _pull_tugged):
				_pull_tugged = _pull_short
				_pull_short = true
				_pull_needs_count += 1
				pull_needs_more_hands.emit(_captured_body, held, pull_hands_required)
			elif amount < tug * 0.5:
				_pull_tugged = false
			_set_pull_fraction(0.0)
		else:
			_pull_short = false
			_set_pull_fraction(clampf(amount / pull_release_distance, 0.0, 1.0) \
				if pull_release_distance > 0.0 else 1.0)
			if _pull_fraction >= 1.0:
				release_captured_body()
				return
			wanted = direction * pull_follow * _pull_fraction
	# It gives way, or goes back, at 0.5 m/s.
	_pull_follow = _pull_follow.move_toward(wanted, delta * 0.5)


func _set_pull_fraction(fraction: float) -> void:
	if fraction == _pull_fraction:
		return
	_pull_fraction = fraction
	pull_progress.emit(_captured_body, fraction)


func _clear_pull() -> void:
	_pull_pickups.clear()
	_pull_starts.clear()
	_pull_fraction = 0.0
	_pull_follow = Vector3.ZERO
	_pull_short = false
	_pull_tugged = false
#endregion
