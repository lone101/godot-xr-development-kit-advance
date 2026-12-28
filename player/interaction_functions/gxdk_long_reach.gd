#-------------------------------------------------------------------------------
# gxdk_long_reach.gd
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
class_name GXDKLongReach
extends GXDKHandAttachment

## Takes grabbables from afar with a ray from the hand.
##
## A child of a [GXDKCollisionHand] (or of an [XRController3D]), next to its [GXDKPickup]. The
## ray points along -Z of this node (on a [GXDKCollisionHand], placed like the [GXDKPointer]).
## When it hits a [RigidBody3D] with an enabled [GXDKReachable] child within
## [member max_distance], that body is the [b]candidate[/b]: it is highlighted and the ray shows.
## Pressing [member grab_action] then takes it, as its [member GXDKReachable.mode] says:[br]
## - [constant GXDKReachable.Mode.PULL]: the body flies to the hand and, when it arrives, the
##   [GXDKPickup] grabs it as if the hand had reached it (its [GXDKGrabPoint], finger poses,
##   signals and hooks). Releasing the grip during the flight lets it go.[br]
## - [constant GXDKReachable.Mode.HOLD_AT_RANGE]: the body stays at its distance and follows the
##   ray, turning with the hand; [member range_action] brings it closer or pushes it away.
##   Releasing the grip lets it go with its speed (a throw).[br][br]
## While the body moves it has the same collision exceptions as a grab by hand (with the player's
## body and with the hand), and a [GXDKSnapZone] that held it releases it; a zone that keeps what
## it holds ([method GXDKSnapZone.keeps_grabbed_body]) is not reached from afar, the hand has to
## pull it free. The long reach yields to the [GXDKPickup]: no candidate while the pickup has
## something within reach or holds something. With a [GXDKHandFocus] on the hand it is its
## function [constant GXDKHandFocus.Function.LONG_REACH].

## Emitted when the candidate changes (null when there is none).
signal candidate_changed(body: PhysicsBody3D)

## Emitted when the grip takes [param body] from afar.
signal reach_started(body: PhysicsBody3D, mode: GXDKReachable.Mode)

## Emitted when the long reach lets [param body] go; [param grabbed] is true when it arrived at
## the hand and the [GXDKPickup] grabbed it.
signal reach_ended(body: PhysicsBody3D, grabbed: bool)

## Grip thresholds (the same hysteresis as [GXDKPickup]).
const PRESS_ON := 0.8
const PRESS_OFF := 0.6
# What the thin ray found (_cast_thin_ray()).
const _THIN_MISS := 0
const _THIN_HIT := 1
const _THIN_BLOCKED := 2

# Every long reach in the tree, to find who reaches a body.
static var _instances: Array[GXDKLongReach] = []

## If disabled, there is no candidate and a body being reached is let go.
@export var enabled: bool = true:
	set(value):
		enabled = value
		if not enabled and not Engine.is_editor_hint():
			release()
			_set_candidate(null)

## Layers the ray hits. Include the walls so that they hide what is behind them, and the UI panels
## (a pointable [Area3D], like a [GXDKUI2Din3D]) so that the ray does not reach through them.
@export_flags_3d_physics var collision_mask: int = \
	GXDKPhysicsLayers.WORLD | GXDKPhysicsLayers.PICKABLE | GXDKPhysicsLayers.UI_POINTER

## Maximum distance of the ray, in metres ([member GXDKReachable.max_distance] can shorten it).
@export_range(0.5, 50.0, 0.1, "or_greater") var max_distance: float = 5.0

## Radius of the aim help: when the thin ray misses, a sphere of this radius cast along it still
## finds a small body. 0 turns it off.
@export_range(0.0, 0.3, 0.005) var aim_radius: float = 0.05:
	set(value):
		aim_radius = value
		_sphere.radius = value

## Action that takes the candidate (the same as the [GXDKPickup]'s [code]grab_action[/code]).
@export var grab_action: String = "grip"

## Speed at which a pulled body flies to the hand, in m/s.
@export_range(0.5, 30.0, 0.1) var pull_speed: float = 6.0

## Distance from the [GXDKPickup] at which a pulled body is handed to it, in metres.
@export_range(0.02, 1.0, 0.01) var arrive_distance: float = 0.15

## A pulled body that does not arrive in this time (blocked) is let go, in seconds.
@export_range(0.2, 10.0, 0.1) var pull_timeout: float = 2.0

## Optional [Vector2] action (a thumbstick) whose Y brings a body held at range closer or pushes it
## away. Empty: the distance does not change.
@export var range_action: String = ""

## Speed of [member range_action], in m/s.
@export_range(0.1, 10.0, 0.1) var range_speed: float = 2.0

## Closest distance of a body held at range, in metres.
@export_range(0.1, 5.0, 0.05) var min_range: float = 0.3

## Show the ray while there is a candidate or a body is being reached.
@export var show_ray: bool = true

## Colour of the ray.
@export var ray_color: Color = Color(0.45, 0.75, 1.0):
	set(value):
		ray_color = value
		_update_ray_color()

## Overlay on the candidate's meshes. Empty uses the kit's highlight (the [GXDKPickup]'s).
@export var highlight_material: Material

var _xr_controller: XRController3D
var _pickup: GXDKPickup
var _player_body: PhysicsBody3D
var _hand_body: PhysicsBody3D
var _exclude: Array[RID] = []
# The rig's colliders (_exclude) are gathered again only after one enters or leaves the rig.
var _exclude_dirty: bool = true
var _exclude_watcher := GXDKSubtreeWatcher.new()
var _ray_query := PhysicsRayQueryParameters3D.new()
var _shape_query := PhysicsShapeQueryParameters3D.new()
var _sphere := SphereShape3D.new()
# Reused results (Godot 4.8, no Dictionary or Array per query).
var _ray_hit := PhysicsIntersectRayResult3D.new()
var _cast := PhysicsCastMotionResult3D.new()
var _rest := PhysicsGetRestInfoResult3D.new()
# _exclude changes version when it is gathered again; each query gets it only then (setting
# exclude rebuilds the server's set). -1: the query has something else (areas looked through).
var _exclude_version: int = 0
var _ray_exclude_version: int = -1
var _shape_exclude_version: int = -1
var _area_exclude: Array[RID] = []
var _candidate: RigidBody3D
var _candidate_point: Vector3
var _reached: RigidBody3D
var _mode: GXDKReachable.Mode = GXDKReachable.Mode.PULL
var _was_pressed: bool = false
var _pull_time: float = 0.0
var _range_offset: Transform3D
var _exceptions: Array[PhysicsBody3D] = []
var _ray_mesh: MeshInstance3D
var _default_highlight: Material = \
	preload("res://addons/gxdk_advance/shaders/highlight_by_vertex.material")


## The long reach that is pulling or holding [param body] at range, or null.
static func reached_by(body: PhysicsBody3D) -> GXDKLongReach:
	for reach in _instances:
		if reach._reached == body and is_instance_valid(body):
			return reach
	return null


## The body the grip would take now, or null.
func get_candidate() -> PhysicsBody3D:
	return _candidate if is_instance_valid(_candidate) else null


## The body being pulled or held at range, or null.
func get_reached() -> PhysicsBody3D:
	return _reached if is_instance_valid(_reached) else null


## True while a body is being pulled or held at range.
func is_reaching() -> bool:
	return get_reached() != null


## What is being done with [method get_reached].
func get_mode() -> GXDKReachable.Mode:
	return _mode


## The [GXDKPickup] of this hand (the one that grabs a pulled body), or null.
func get_pickup() -> GXDKPickup:
	return _pickup


## Lets go the body being reached (it keeps its speed).
func release() -> void:
	if _reached:
		_end(false)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if not GXDKCollisionHand.get_xr_collision_hand(self) and not GXDK.get_xr_controller(self):
		warnings.push_back("This node must be below a GXDKCollisionHand or an XRController3D.")
	elif not _find_pickup():
		warnings.push_back("Without a GXDKPickup on this hand, PULL bodies can't be taken.")
	return warnings


func _enter_tree() -> void:
	super()
	if _xr_collision_hand:
		# Placed like the GXDKPointer.
		bone_name = "LeftMiddleMetacarpal" if _xr_collision_hand.hand == 0 \
			else "RightMiddleMetacarpal"
		position_offset = Vector3(0.03 if _xr_collision_hand.hand == 0 else -0.03, 0.0, -0.06)
	else:
		_xr_controller = GXDK.get_xr_controller(self)
	if Engine.is_editor_hint():
		return
	if not _instances.has(self):
		_instances.push_back(self)
	_exclude_dirty = true
	if not _exclude_watcher.changed.is_connected(_on_rig_changed):
		_exclude_watcher.changed.connect(_on_rig_changed)
	_exclude_watcher.watch(GXDK.get_xr_origin(self))
	_player_body = null
	_hand_body = null
	if _xr_collision_hand:
		_hand_body = _xr_collision_hand
		var parent := _xr_collision_hand.get_collision_parent()
		_player_body = parent as PhysicsBody3D
	elif _xr_controller:
		_player_body = GXDK.get_collision_object(_xr_controller) as PhysicsBody3D


func _ready() -> void:
	if Engine.is_editor_hint():
		set_physics_process(false)
		return
	_ray_mesh = MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.002
	mesh.bottom_radius = 0.004
	mesh.height = 1.0
	mesh.radial_segments = 8
	mesh.rings = 1
	mesh.cap_top = false
	mesh.cap_bottom = false
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = material
	_ray_mesh.mesh = mesh
	_ray_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ray_mesh.visible = false
	add_child(_ray_mesh, false, Node.INTERNAL_MODE_BACK)
	_update_ray_color()
	_sphere.radius = aim_radius
	_shape_query.shape = _sphere
	process_physics_priority = -90


func _exit_tree() -> void:
	if not Engine.is_editor_hint():
		release()
		_set_candidate(null)
		_instances.erase(self)
		_exclude_watcher.unwatch()
	_xr_controller = null
	_pickup = null
	super()


func _physics_process(delta: float) -> void:
	if not _pickup or not is_instance_valid(_pickup) or not _pickup.is_inside_tree():
		_pickup = _find_pickup()
	var pressed := _is_grip_pressed()
	var press := pressed and not _was_pressed
	var release_edge := not pressed and _was_pressed
	_was_pressed = pressed
	var toggle := _pickup != null and _pickup.grab_toggle

	if _reached and not is_instance_valid(_reached):
		_reached = null
		_exceptions.clear()
	if _reached:
		# GXDK Advance (P62): the grip is ours; the hand takes nothing else late meanwhile.
		if _pickup:
			_pickup.cancel_late_grab()
		if (toggle and press) or (not toggle and release_edge):
			_end(false)
		elif _mode == GXDKReachable.Mode.PULL:
			_pull(delta)
		else:
			_hold_at_range(delta)
		_update_ray()
		return

	if not enabled or not _have_tracking():
		_set_candidate(null)
		_update_ray()
		return

	_set_candidate(_find_candidate())
	if press and _candidate:
		_start(_candidate)
	_update_ray()


func _start(body: RigidBody3D) -> void:
	var reachable := GXDKReachable.get_reachable(body)
	_mode = reachable.mode
	_set_candidate(null)
	_reached = body
	_pull_time = 0.0
	var snap_zone := GXDKSnapZone.captured_by(body)
	if snap_zone:
		snap_zone.release_captured_body()
	for other: PhysicsBody3D in [_player_body, _hand_body]:
		if other:
			GXDK.add_collision_exception(other, body)
			_exceptions.push_back(other)
	_range_offset = global_transform.affine_inverse() * body.global_transform
	body.sleeping = false
	reach_started.emit(body, _mode)
	# Its grab behaviour only runs while something has the body; this frame (-90) counts.
	var behaviour := GXDKRigidBodyBehaviour.get_behaviour_node(body) as GXDKGrabBehaviour \
		if is_instance_valid(body) else null
	if behaviour:
		behaviour.wake(true)


func _end(grabbed: bool) -> void:
	var body := _reached
	_reached = null
	for other in _exceptions:
		if is_instance_valid(other) and is_instance_valid(body):
			GXDK.remove_collision_exception(other, body)
	_exceptions.clear()
	if is_instance_valid(body):
		reach_ended.emit(body, grabbed)


# Flies the body to the hand and hands it to the pickup.
func _pull(delta: float) -> void:
	_pull_time += delta
	if not _pickup or not _pickup.enabled or _pickup.has_picked_up() \
			or GXDKPickup.picked_up_by(_reached) or _pull_time > pull_timeout:
		_end(false)
		return
	var to := _pickup.global_position - _reached.global_position
	var distance := to.length()
	if distance <= arrive_distance:
		_hand_over()
		return
	# Slow down on arrival instead of overshooting.
	var speed := minf(pull_speed, distance * 8.0)
	_reached.sleeping = false
	_reached.linear_velocity = to / distance * speed
	_reached.angular_velocity *= 0.8


func _hand_over() -> void:
	var body := _reached
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO
	var grab := GXDKPickup.GrabObject.new()
	grab.body = body
	grab.grab_point = _closest_grab_point(body)
	var from := _pickup.global_position
	_ray_query.from = from
	_ray_query.to = body.global_position
	_ray_query.collision_mask = body.collision_layer
	# _cast_thin_ray() leaves areas on: an Area3D in between would hide the grab point.
	_ray_query.collide_with_areas = false
	_ray_query.collide_with_bodies = true
	_set_ray_exclude(_exclude_list())
	if get_world_3d().direct_space_state.intersect_ray_into(_ray_query, _ray_hit) \
			and _ray_hit.collider == body:
		grab.collision_point = _ray_hit.position
		grab.collision_normal = _ray_hit.normal
	else:
		grab.collision_point = body.global_position
		grab.collision_normal = (from - body.global_position).normalized()
	# The pickup adds its own collision exceptions before ours are removed.
	_pickup.pickup_object(grab)
	_end(true)


# Holds the body at its distance along the ray.
func _hold_at_range(delta: float) -> void:
	if GXDKPickup.picked_up_by(_reached):
		_end(false)
		return
	if range_action != "":
		var stick := _get_vector(range_action)
		if absf(stick.y) > 0.2:
			var direction := _range_offset.origin.normalized()
			var distance := _range_offset.origin.length() + stick.y * range_speed * delta
			distance = clampf(distance, min_range, _max_distance_for(_reached))
			_range_offset.origin = direction * distance
	var target := global_transform * _range_offset
	var behaviour := GXDKRigidBodyBehaviour.get_behaviour_node(_reached) as GXDKGrabBehaviour
	if behaviour:
		target = behaviour.constrain_target(target)
	_reached.sleeping = false
	GXDK.apply_force_to_target(delta, _reached, target.origin)
	GXDK.apply_torque_to_target(delta, _reached, target.basis.orthonormalized())


func _find_candidate() -> RigidBody3D:
	if not is_inside_tree():
		return null
	# The pickup goes first.
	if _pickup and (_pickup.has_picked_up() or _pickup.get_closest_body()):
		return null
	var exclude := _exclude_list()
	var thin := _cast_thin_ray(exclude)
	if thin == _THIN_BLOCKED:
		return null
	if thin == _THIN_HIT:
		var point := _ray_hit.position
		var body := _reachable_body(_ray_hit.collider, point)
		if body:
			_candidate_point = point
			return body
	return _cast_aim_help(exclude) if aim_radius > 0.0 else null


# The first body on the ray, through areas that are not UI: _THIN_HIT leaves it in _ray_hit. A
# UI panel in front gives _THIN_BLOCKED: it belongs to the pointer.
func _cast_thin_ray(exclude: Array[RID]) -> int:
	var space := get_world_3d().direct_space_state
	_ray_query.from = global_position
	_ray_query.to = global_position - global_basis.z.normalized() * max_distance
	_ray_query.collision_mask = collision_mask
	_ray_query.collide_with_areas = true
	_ray_query.collide_with_bodies = true
	_set_ray_exclude(exclude)
	for i in 4:
		if not space.intersect_ray_into(_ray_query, _ray_hit):
			return _THIN_MISS
		var collider := _ray_hit.collider
		if not collider is Area3D:
			return _THIN_HIT
		if collider.has_method("_xr_pointer_input"):
			return _THIN_BLOCKED
		# Another area (a trigger zone): look through it.
		if i == 0:
			_area_exclude.assign(exclude)
		_area_exclude.push_back(_ray_hit.collider_rid)
		_ray_query.exclude = _area_exclude
		_ray_exclude_version = -1
	return _THIN_MISS


# Gives _ray_query the exclusions of _exclude_list() if it does not have them already.
func _set_ray_exclude(exclude: Array[RID]) -> void:
	if _ray_exclude_version != _exclude_version:
		_ray_exclude_version = _exclude_version
		_ray_query.exclude = exclude


# Aim help: a sphere of [member aim_radius] cast along the ray.
func _cast_aim_help(exclude: Array[RID]) -> RigidBody3D:
	var space := get_world_3d().direct_space_state
	var motion := -global_basis.z.normalized() * max_distance
	_shape_query.transform = Transform3D(Basis(), global_position)
	_shape_query.motion = motion
	_shape_query.collision_mask = collision_mask
	_shape_query.collide_with_areas = false
	_shape_query.collide_with_bodies = true
	if _shape_exclude_version != _exclude_version:
		_shape_exclude_version = _exclude_version
		_shape_query.exclude = exclude
	# A miss gives false (and 1.0, 1.0), like cast_motion()'s [1.0, 1.0].
	if not space.cast_motion_into(_shape_query, _cast) or _cast.unsafe_fraction >= 1.0:
		return null
	var fraction := _cast.unsafe_fraction
	_shape_query.transform = Transform3D(Basis(), global_position + motion * fraction)
	_shape_query.motion = Vector3.ZERO
	if not space.get_rest_info_into(_shape_query, _rest):
		return null
	var point := _rest.point
	var body := _reachable_body(instance_from_id(_rest.collider_id), point)
	if body:
		_candidate_point = point
	return body


# [param collider] if the long reach can take it from here.
func _reachable_body(collider: Object, point: Vector3) -> RigidBody3D:
	if not collider is RigidBody3D:
		return null
	var body := collider as RigidBody3D
	var reachable := GXDKReachable.get_reachable(body)
	if not reachable or not reachable.enabled:
		return null
	if (point - global_position).length() > _max_distance_for(body):
		return null
	if reachable.mode == GXDKReachable.Mode.PULL and (not _pickup or not _pickup.enabled):
		return null
	# A zone that keeps it (grab_locked, pull_release_distance) gives it only to a hand that pulls it
	# free.
	var zone := GXDKSnapZone.captured_by(body)
	if GXDKPickup.picked_up_by(body) or reached_by(body) or (zone and zone.keeps_grabbed_body()):
		return null
	return body


func _max_distance_for(body: RigidBody3D) -> float:
	var reachable := GXDKReachable.get_reachable(body)
	if reachable and reachable.max_distance > 0.0:
		return minf(reachable.max_distance, max_distance)
	return max_distance


func _set_candidate(body: RigidBody3D) -> void:
	if body == _candidate:
		return
	_remove_highlight()
	_candidate = body
	if is_instance_valid(_candidate):
		_add_highlight(_candidate)
	candidate_changed.emit(get_candidate())


func _add_highlight(body: Node3D) -> void:
	var material := highlight_material if highlight_material else _default_highlight
	for mesh in GXDKHighlight.get_meshes(body):
		GXDKHighlight.add(self, mesh, material)


func _remove_highlight() -> void:
	GXDKHighlight.remove_all(self)


func _update_ray() -> void:
	if not _ray_mesh:
		return
	var end := Vector3.ZERO
	var visible := false
	if show_ray and enabled:
		if is_instance_valid(_reached):
			end = _reached.global_position
			visible = true
		elif is_instance_valid(_candidate):
			end = _candidate_point
			visible = true
	if visible:
		var length := (end - global_position).length()
		visible = length > 0.01
		if visible:
			# The mesh is along +Y: turn it towards the end point in this node's space.
			var local_end := global_transform.affine_inverse() * end
			var y := local_end.normalized()
			var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
			var z := x.cross(y)
			_ray_mesh.transform = Transform3D(Basis(x, y * local_end.length(), z), local_end * 0.5)
	_ray_mesh.visible = visible


func _update_ray_color() -> void:
	if not _ray_mesh:
		return
	var material := (_ray_mesh.mesh as CylinderMesh).material as StandardMaterial3D
	material.albedo_color = ray_color


func _closest_grab_point(body: PhysicsBody3D) -> GXDKGrabPoint:
	var left := _is_left_hand()
	var hand_position := _pickup.global_position
	var closest: GXDKGrabPoint
	var closest_distance := INF
	for child in body.get_children():
		if not child is GXDKGrabPoint or not child.enabled:
			continue
		var point: GXDKGrabPoint = child
		if (left and not point.left_hand) or (not left and not point.right_hand):
			continue
		var distance := (point.get_hand_transform(hand_position).origin - hand_position) \
			.length_squared()
		if distance < closest_distance:
			closest = point
			closest_distance = distance
	return closest


# The player's body, the hand and every collider under the XR origin (avatar bones, fingers...),
# gathered again only after a collider enters or leaves the rig.
func _exclude_list() -> Array[RID]:
	if not _exclude_dirty:
		return _exclude
	_exclude_dirty = false
	_exclude_version += 1
	_exclude.clear()
	if _player_body:
		_exclude.push_back(_player_body.get_rid())
	if _hand_body:
		_exclude.push_back(_hand_body.get_rid())
	var origin := GXDK.get_xr_origin(self)
	if origin:
		for node in origin.find_children("*", "CollisionObject3D", true, false):
			_exclude.push_back((node as CollisionObject3D).get_rid())
	return _exclude


func _on_rig_changed(node: Node) -> void:
	if node is CollisionObject3D:
		_exclude_dirty = true


func _find_pickup() -> GXDKPickup:
	var hand: Node = _xr_collision_hand if _xr_collision_hand else GXDK.get_xr_controller(self)
	if not hand:
		hand = get_parent()
	return GXDKPickup.get_pickup(hand) if hand is Node3D else null


func _is_left_hand() -> bool:
	if _xr_collision_hand:
		return _xr_collision_hand.hand == 0
	if _xr_controller:
		return _xr_controller.get_tracker_hand() == XRPositionalTracker.TRACKER_HAND_LEFT
	return false


func _have_tracking() -> bool:
	if _xr_collision_hand:
		return _xr_collision_hand.get_has_tracking_data()
	if _xr_controller:
		return _xr_controller.get_has_tracking_data()
	return false


func _get_input(action: String) -> Variant:
	if _xr_collision_hand:
		return _xr_collision_hand.get_input(action)
	if _xr_controller:
		return _xr_controller.get_input(action)
	return null


func _get_vector(action: String) -> Vector2:
	var input: Variant = _get_input(action)
	return input if input is Vector2 else Vector2.ZERO


func _is_grip_pressed() -> bool:
	var input: Variant = _get_input(grab_action)
	if input is bool:
		return input
	if input is float:
		return input > (PRESS_OFF if _was_pressed else PRESS_ON)
	return false
