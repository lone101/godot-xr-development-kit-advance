#-------------------------------------------------------------------------------
# gxdk_pickup.gd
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
class_name GXDKPickup
extends Node3D


## GXDK Pickup Script
##
## This script implements logic for picking up physics objects.
## This script works best when childed to an [GXDKCollisionHand] object.

#region Signals
## Inform that this hand has picked up this object (also if this is the second hand).
signal picked_up(by : GXDKPickup, what : PhysicsBody3D)

## Inform that this hand has dropped this object (also if this object is still held by the other hand).
signal dropped(by : GXDKPickup, what : PhysicsBody3D)
#endregion

enum PickedUpByMode {
	ANY,
	PRIMARY,
	SECONDARY
}

# Class for storing our highlight overrule data
class HighlightedBody extends RefCounted:
	var original_materials: Dictionary[MeshInstance3D, Material]
	var pickups: Array[GXDKPickup]

# Class for storing object info for grabbing
class GrabObject extends RefCounted:
	var body: PhysicsBody3D
	var grab_point: GXDKGrabPoint
	var collision_point: Vector3
	var collision_normal: Vector3

# Array of all current pickup handlers
static var _pickup_handlers: Array[GXDKPickup]

# We only want one hand to highlight
static var _highlighted_bodies: Dictionary[Node3D, HighlightedBody]

#region Export variables
## If ticked we monitor for things we can pick up
@export var enabled: bool = true:
	set(value):
		enabled = value

## We only pick up items present in these physics layers
@export_flags_3d_physics var collision_mask: int = 1:
	set(value):
		collision_mask = value

## How far from our pickup function we check if there are items to pick up.
@export var detection_radius: float = 0.3:
	set(value):
		detection_radius = value
		# GXDK Advance (P43): the shape's radius is set here, not every frame.
		if _detection_shape:
			_detection_shape.radius = value
		if is_inside_tree():
			_update_detection_radius()

## Offset our detection area
@export var detection_offset: Vector3 = Vector3(0.0, 0.0, -0.06):
	set(value):
		detection_offset = value

		if _editor_mesh_instance:
			_editor_mesh_instance.position = detection_offset

## The action we check when grabbing things
@export var grab_action: String = "grip"

## If false we need to continously hold our grab button, if true we toggle
## Note: with keyboard entry toggle is enforced
@export var grab_toggle: bool = false

## If nothing is in reach when the hand closes, what comes into reach within this time, with the
## hand still closed, is grabbed. 0: only what is in reach on the frame it closes.
## GXDK Advance (P62).
@export_range(0.0, 1.0, 0.01, "or_greater", "suffix:s") var late_grab_time: float = 0.2

## When the second hand lets go of an object, how long do we delay our "snap"
@export_range(0.0, 2.0, 0.01) var two_hand_delay = 0.5

## When an object is let go by one hand, but still held by another
## this factor is applied to soften our let go action.
@export_range(0.01, 1.00, 0.01) var let_go_factor = 0.3
#endregion


#region Private variables
# Node helpers
var _xr_origin: XROrigin3D
var _xr_controller: XRController3D
var _xr_collision_hand: GXDKCollisionHand
var _xr_player_object: CollisionObject3D
var _was_player_basis: Basis

# Object detection
var _detection_shape: SphereShape3D
var _detection_query: PhysicsShapeQueryParameters3D
var _detection_exclude : Array[RID]
# GXDK Advance (P43): reused result of the detection query (no Dictionary per frame).
var _detection_result := PhysicsGetRestInfoResult3D.new()

# Visualisation in the editor
var _editor_sphere: SphereMesh
var _editor_mesh_instance: MeshInstance3D

# Tracks if our input is currently in grab mode (even if we're not holding anything)
var _is_grab: bool = false

# Remember if our XR action was pressed last frame
var _was_xr_pressed: bool = false

# GXDK Advance (P62): what is left of late_grab_time since the hand closed on nothing.
var _late_grab_left: float = 0.0

# True if we're updating our transform
var _updating_transform: bool = false

# What is currently our closest object
var _closest_object: GrabObject

# What are we holding and by which grab point
var _picked_up: PhysicsBody3D
var _picked_up_to_org_target: Transform3D
var _grab_point: GXDKGrabPoint
var _grab_offset: Transform3D
# GXDK Advance (P66): what takes the held object's target from where the object was when grabbed
# to where the controller puts it, eased out in _grab_settle_duration (_grab_settle_left to go).
var _grab_settle: Transform3D
var _grab_settle_left: float = 0.0
var _grab_settle_duration: float = 0.1
var _pivot_on_primary: bool = false
var _grab_as_static_body: bool = false
var _two_hand_delay: float = 0.0
# GXDK Advance (P24): the GXDKGrabBehaviour of what we hold, if any.
var _grab_behaviour: GXDKGrabBehaviour
# Result of the last _xr_custom_pickup_handler call: false lets our static body logic run.
var _custom_handled: bool = true
# GXDK Advance (P51): the GXDKSnapZone that keeps what we hold until we pull it free.
var _holding_zone: GXDKSnapZone

# Static object lerp duration, time in second that it will take to rotate move the players body into position.
# Should make this setable at some point
var _static_velocity_lerp_duration: float = 0.1

# If true, we are the primary hand holding this object (for 2 handed)
var _is_primary: bool = false

# Our highlight material
var _highlight_material: ShaderMaterial = \
	preload("res://addons/gxdk_advance/shaders/highlight_by_vertex.material")
#endregion


#region Public functions
## Find an GXDKPickup function that is a child of the given parent
static func get_pickup(parent : Node) -> GXDKPickup: # Node: a hand may hold a Control (P33)
	for child in parent.get_children():
		if child is GXDKPickup:
			return child

		var pickup = GXDKPickup.get_pickup(child)
		if pickup:
			return pickup

	return null

## Find which pickup handler has picked up this object
static func picked_up_by(what: PhysicsBody3D = null, mode: PickedUpByMode = PickedUpByMode.ANY, exclude: Array[GXDKPickup] = []) -> GXDKPickup:
	var by : GXDKPickup
	for pickup : GXDKPickup in _pickup_handlers:
		if pickup in exclude:
			# In our exclude list? Skip.
			continue
		elif what and pickup._picked_up != what:
			# Hasn't picked up this object? Skip.
			continue
		elif not what and not pickup.has_picked_up():
			# Any object but we haven't picked anything up? Skip.
			continue

		by = pickup

		# If this is our primary, return that
		if pickup._is_primary and mode != PickedUpByMode.SECONDARY:
			return by
		elif not pickup._is_primary and mode == PickedUpByMode.SECONDARY:
			return by

	if mode == PickedUpByMode.ANY:
		# If we found one, it will be our secondary hand
		return by
	else:
		return null


## How many hands have picked up this object?
static func picked_up_count(what : PhysicsBody3D) -> int:
	var count: int = 0
	for pickup : GXDKPickup in _pickup_handlers:
		if pickup._picked_up == what:
			count += 1

	return count


## Returns true if we've picked up something (/are holding onto something)
func has_picked_up() -> bool:
	if is_instance_valid(_picked_up):
		return true
	return false


## Returns the object we're currently holding
func get_picked_up() -> PhysicsBody3D:
	if is_instance_valid(_picked_up):
		return _picked_up
	return null


## Returns the object the grab would pick up now (the highlighted one), if any.
## GXDK Advance (P18).
func get_closest_body() -> PhysicsBody3D:
	if _closest_object and is_instance_valid(_closest_object.body):
		return _closest_object.body
	return null


## Returns true if this hand holds a static handhold that moves the player
## (climbing). GXDK Advance (P20).
func is_climbing() -> bool:
	if not is_instance_valid(_picked_up) or not _grab_as_static_body or not _xr_player_object:
		return false
	return not (_picked_up.has_method("_xr_custom_pickup_handler") and _custom_handled)


## Returns the grab point on the object we've picked up
func get_picked_up_grab_point() -> GXDKGrabPoint:
	if is_instance_valid(_grab_point):
		return _grab_point
	return null


## Returns true if we're the primary hand holding this object
func is_primary() -> bool:
	return _is_primary


## Return the grab offset for this pickup object
func get_grab_offset() -> Transform3D:
	return _grab_offset


## Return our collision hand (if applicable)
func get_xr_collision_hand() -> GXDKCollisionHand:
	return _xr_collision_hand


## Return our controller target for this hand.
func get_controller_target() -> Transform3D:
	var target: Transform3D
	if _xr_collision_hand:
		target = _xr_collision_hand.get_tracked_transform()
	elif _xr_controller:
		target = _xr_controller.global_transform
	else:
		return Transform3D()

	return target


## Ends the late grab ([member late_grab_time]) of this closing of the hand: nothing that comes
## into reach is grabbed until it opens and closes again. For a function that takes the grip with
## an empty hand. GXDK Advance (P62).
func cancel_late_grab() -> void:
	_late_grab_left = 0.0


## Pick up this object
func pickup_object(object : GrabObject):
	var inv_picked_up_global_transform: Transform3D = object.body.global_transform.inverse()

	# Get our current tracker position
	var target: Transform3D
	if _xr_collision_hand:
		target = _xr_collision_hand.get_tracked_transform()
	elif _xr_controller:
		target = _xr_controller.global_transform
	else:
		push_error("Controller not found!")
		return

	# GXDK Advance (P62): the hand has what it wanted.
	cancel_late_grab()

	# Remember our offset between our target and picked up object
	_picked_up_to_org_target = inv_picked_up_global_transform * target

	# No longer show highlighted
	_remove_highlight(object.body)

	# Check if attached to snapzone
	var snap_zone: GXDKSnapZone = GXDKSnapZone.captured_by(object.body)
	if snap_zone:
		# GXDK Advance (P51): a zone that keeps it holds it until the hand pulls it free.
		if snap_zone.keeps_grabbed_body():
			_holding_zone = snap_zone
		else:
			snap_zone.release_captured_body()

	var other: GXDKPickup = picked_up_by(object.body)
	if other:
		# We are secondary
		_is_primary = false

		# Reset some things on our other hand
		other._two_hand_delay = 0.0
		other._picked_up_to_org_target = inv_picked_up_global_transform * other.get_controller_target()
	else :
		_is_primary = true
		_two_hand_delay = 0.0

	# In case we need it, initialise our was player basis at pickup.
	if _xr_player_object:
		_was_player_basis = _xr_player_object.basis

	# Remember state
	_picked_up = object.body
	_custom_handled = true

	if object.body is RigidBody3D or object.body is PhysicalBone3D:
		# Make sure our body doesn't collide with things we've picked up
		GXDK.add_collision_exception(_xr_player_object, object.body)

		# Get some behaviour characteristics
		var rigid_body_behaviour: GXDKRigidBodyBehaviour = GXDKRigidBodyBehaviour.get_behaviour_node(object.body)
		if rigid_body_behaviour:
			_pivot_on_primary = rigid_body_behaviour.pivot_on_primary
			_grab_as_static_body = rigid_body_behaviour.grab_as_static_body
			_grab_behaviour = rigid_body_behaviour as GXDKGrabBehaviour
			# GXDK Advance (P45): the grab behaviour only runs while something has the body.
			if _grab_behaviour:
				_grab_behaviour.wake()
		else:
			_pivot_on_primary = false
			_grab_as_static_body = false

		# If object is frozen, always treat like a static body.
		if object.body is RigidBody3D and object.body.freeze:
			_grab_as_static_body = true

		# GXDK Advance (P51): frozen by the zone that keeps it, it is no handhold.
		if _holding_zone:
			_grab_as_static_body = false
	elif object.body is StaticBody3D:
		_pivot_on_primary = false
		_grab_as_static_body = true

	if _xr_collision_hand:
		# Make a collision exception between hand and picked up object
		GXDK.add_collision_exception(_xr_collision_hand, _picked_up)

	# Use the grab point we detected.
	_grab_point = object.grab_point

	# Figure out our grab position and finger poses
	var grab_transform: Transform3D 
	var finger_poses: GXDKFingerPoses
	var open_finger_poses: GXDKFingerPoses
	if _grab_point:
		grab_transform = _grab_point.get_hand_transform(global_position)
		finger_poses = _grab_point.finger_poses
		open_finger_poses = _grab_point.open_finger_poses
	else:
		grab_transform = _get_hand_transform_from_surface(object.collision_point, object.collision_normal)
	var local_grab_transform: Transform3D = inv_picked_up_global_transform * grab_transform

	# Calculate the offset between our controller position, and the object we picked up.
	# GXDK Advance (P66): with a collision hand, from the hand we hang from and not from the
	# controller: the physical hand is seldom on the controller (least of all touching what it
	# grabs), and that gap kept the hand away from its grab point until the release.
	var target_offset: Transform3D
	if _xr_collision_hand:
		target_offset = global_transform.affine_inverse() * _xr_collision_hand.global_transform
	else:
		target_offset = global_transform.inverse() * target

	_grab_offset = local_grab_transform * target_offset

	# GXDK Advance (P66): the object goes from where it is to where the controller puts it in
	# _grab_settle_duration instead of jumping there.
	if _xr_collision_hand:
		_grab_settle = _grab_offset.affine_inverse() * inv_picked_up_global_transform * target
		_grab_settle_left = _grab_settle_duration

	if _xr_collision_hand:
		# Apply target override, with finger poses based on what we've picked up (if applicable)
		_xr_collision_hand.add_target_override(
			_picked_up, 1, _grab_offset, finger_poses, open_finger_poses)

		# TODO, should make this an automatic when target override changes

		# Now animate our hand from our current location to our new location
		_xr_collision_hand.tween_hand_from_location(target)
	elif _xr_controller and _xr_controller.has_method("picked_up_object"):
		# Sent signal to controller we've now picked up this object.
		_xr_controller.picked_up_object(_picked_up, _is_primary, finger_poses, open_finger_poses)

	# GXDK Advance (P51): the zone measures our pull from here.
	if _holding_zone:
		_holding_zone._pull_begin(self)

	# Send out a signal to let those wanting to know that we picked something up
	picked_up.emit(self, _picked_up)

	# Let object know that we picked it up
	if _picked_up.has_method("picked_up"):
		_picked_up.picked_up(self)


## Drop object we're currently holding
func drop_held_object( \
	apply_linear_velocity : Vector3 = Vector3(), apply_angular_velocity : Vector3 = Vector3() \
	) -> void:
	# GXDK Advance (P62): what was let go is not taken back without closing the hand again.
	cancel_late_grab()

	# GXDK Advance (P51): the zone that keeps it stops measuring our pull.
	if _holding_zone:
		if is_instance_valid(_holding_zone):
			_holding_zone._pull_end(self)
		_holding_zone = null

	if not is_instance_valid(_picked_up):
		# Just in case
		_picked_up = null
		_grab_point = null
		_grab_offset = Transform3D()
		_grab_settle_left = 0.0
		_is_primary = false
		return

	var was_picked_up = _picked_up

	# Process letting go
	if _xr_collision_hand:
		GXDK.remove_collision_exception(_xr_collision_hand, _picked_up)

		_xr_collision_hand.remove_target_override(_picked_up)

		# Reset our tween
		_xr_collision_hand.reset_tween()
	elif _xr_controller and _xr_controller.has_method("dropped_object"):
		# Tell controller we are no longer holding this.
		_xr_controller.dropped_object(_picked_up)

	# And we're no longer holding something
	_picked_up = null
	_grab_point = null
	_grab_offset = Transform3D()
	_grab_settle_left = 0.0
	_is_primary = false
	_pivot_on_primary = false
	_grab_as_static_body = false
	_grab_behaviour = null

	if _xr_player_object and (was_picked_up is RigidBody3D or was_picked_up is PhysicalBone3D):
		GXDK.remove_collision_exception(_xr_player_object, was_picked_up)

	for other : GXDKPickup in _pickup_handlers:
		if other == self:
			# This is us
			pass
		elif is_instance_valid(other._picked_up):
			if other._picked_up == was_picked_up:
				# If it isn't already primary, this is now our primary
				other._is_primary = true

			other._two_hand_delay = two_hand_delay
			# GXDK Advance (P63): a body taken out of the tree has no place to measure from.
			if other._picked_up.is_inside_tree():
				other._picked_up_to_org_target = other._picked_up.global_transform.inverse() \
					* other.get_controller_target()

	if was_picked_up.has_method("dropped"):
		was_picked_up.dropped(self)

	# Send out a signal to let those wanting to know that we dropped something
	dropped.emit(self, was_picked_up)
#endregion


#region Private export variable update functions
# Update our detection radius
func _update_detection_radius():
	if _editor_mesh_instance:
		# Just scale it, prevents having to recreate mesh
		_editor_mesh_instance.scale = Vector3(detection_radius, detection_radius, detection_radius)
#endregion


#region Private Godot functions
# Verifies if we have a valid configuration.
func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()

	var xr_controller = GXDK.get_xr_controller(self)
	var xr_collision_hand = GXDKCollisionHand.get_xr_collision_hand(self)

	if not xr_controller and not xr_collision_hand:
		warnings.push_back("This node requires an XRController3D or GXDKCollisionHand as an anchestor.")

	# Return warnings
	return warnings


# Validate properties, or change their properties
func _validate_property(property: Dictionary) -> void:
	# We control these
	if _xr_collision_hand and property.name in [ "position", "rotation", "scale", "rotation_edit_mode", "rotation_order", "top_level" ]:
		property.usage = PROPERTY_USAGE_NONE


# Exclude any collision children related to this node
func _exclude_collision_children(parent: Node):
	for child in parent.get_children():
		if child is CollisionObject3D:
			_detection_exclude.push_back(child.get_rid())

		_exclude_collision_children(child)


# Called when node enters the scene tree
func _enter_tree():
	_detection_exclude.clear()

	# Exclude any collision parents of our node
	var parent = get_parent()
	while parent:
		if parent is CollisionObject3D:
			_detection_exclude.push_back(parent.get_rid())
		parent = parent.get_parent()

	_xr_origin = GXDK.get_xr_origin(self)
	_exclude_collision_children(_xr_origin)

	# GXDK Advance (P43): the exclusions only change here, so the query gets them here.
	if _detection_query:
		_detection_query.exclude = _detection_exclude

	_xr_collision_hand = GXDKCollisionHand.get_xr_collision_hand(self)
	if _xr_collision_hand:
		_xr_player_object = _xr_collision_hand.get_collision_parent()

		_xr_collision_hand.hand_mesh_changed.connect(_on_hand_mesh_changed)
		_xr_collision_hand.skeleton_updated.connect(_on_skeleton_updated)
		_on_skeleton_updated()

	else:
		_xr_controller = GXDK.get_xr_controller(self)
		if _xr_controller:
			_xr_player_object = GXDK.get_collision_object(_xr_controller)

	notify_property_list_changed()


# Called when the node enters the scene tree for the first time.
func _ready():
	# In editor, just create visual aid
	if Engine.is_editor_hint():
		var material : ShaderMaterial = ShaderMaterial.new()
		material.shader = preload("res://addons/gxdk_advance/shaders/unshaded_with_alpha.gdshader")
		material.set_shader_parameter("albedo", Color("#00b6b71b"))

		_editor_sphere = SphereMesh.new()
		_editor_sphere.radius = 1.0
		_editor_sphere.height = 2.0
		_editor_sphere.radial_segments = 32
		_editor_sphere.rings = 16
		_editor_sphere.material = material

		_editor_mesh_instance = MeshInstance3D.new()
		_editor_mesh_instance.mesh = _editor_sphere
		_editor_mesh_instance.position = detection_offset
		add_child(_editor_mesh_instance, false, Node.INTERNAL_MODE_BACK)

		# For now visualize our center, but this should be replaced by a gizmo!!
		var center_mesh_instance = MeshInstance3D.new()
		center_mesh_instance.mesh = _editor_sphere
		_editor_mesh_instance.add_child(center_mesh_instance)
		center_mesh_instance.scale = Vector3(0.1, 0.1, 0.1)

		_update_detection_radius()
		return

	process_physics_priority = -91

	# Add this to our list of active pickup handlers
	_pickup_handlers.push_back(self)

	# Create our detection shape
	_detection_shape = SphereShape3D.new()

	# Create our detection query
	_detection_query = PhysicsShapeQueryParameters3D.new()
	_detection_query.shape = _detection_shape
	# GXDK Advance (P43): radius and exclusions are set once, not every frame.
	_detection_shape.radius = detection_radius
	_detection_query.exclude = _detection_exclude

	_update_detection_radius()


# Called when node exits the scene tree
func _exit_tree():
	_detection_exclude.clear()

	if not Engine.is_editor_hint():
		if _closest_object and is_instance_valid(_closest_object.body):
			_remove_highlight(_closest_object.body)

		drop_held_object()

		# Remove us from the pickup handlers
		if _pickup_handlers.has(self):
			_pickup_handlers.erase(self)

	_xr_origin = null
	if _xr_collision_hand:
		_xr_collision_hand.hand_mesh_changed.disconnect(_on_hand_mesh_changed)
		_xr_collision_hand.skeleton_updated.disconnect(_on_skeleton_updated)
		_xr_collision_hand = null
	_xr_controller = null
	_xr_player_object = null


# Runs every frame
func _process(delta):
	# Don't run in editor
	if Engine.is_editor_hint():
		return

	# GXDK Advance (P62): the late grab's time passes whatever else happens.
	_late_grab_left = maxf(_late_grab_left - delta, 0.0)

	# If we don't have a controller ancestor, nothing we can do
	if not _xr_controller and not _xr_collision_hand:
		return

	# if we're not tracking, do nothing
	if not _have_tracking_data():
		# We do not drop what we hold (right away)
		return

	# Get some info from our pose
	var linear_velocity : Vector3 = Vector3()
	var angular_velocity : Vector3 = Vector3()
	var pose : XRPose = _get_pose()
	if pose:
		linear_velocity = pose.linear_velocity
		angular_velocity = pose.angular_velocity

	# Object we picked up no longer exists? Drop it
	if _picked_up and not is_instance_valid(_picked_up):
		drop_held_object(linear_velocity, angular_velocity)

	# Our pickup handler is no longer enabled? Drop what we're holding
	if not enabled and _picked_up:
		drop_held_object(linear_velocity, angular_velocity)

	# Check our grab status
	var was_grab = _is_grab
	var xr_grab_float : float = _get_grab_value()
	var threshold : float = 0.6 if _was_xr_pressed else 0.8
	var xr_pressed : bool = xr_grab_float > threshold
	if xr_pressed != _was_xr_pressed:
		_was_xr_pressed = xr_pressed
		if grab_toggle:
			_is_grab = not _is_grab
		else:
			_is_grab = xr_pressed
	elif InputMap.has_action(grab_action) and Input.is_action_just_pressed(grab_action):
		# Toggle
		_is_grab = not _is_grab

	if _picked_up:
		if _is_grab:
			return

		drop_held_object(linear_velocity, angular_velocity)
	elif not _is_grab:
		cancel_late_grab()
	elif not was_grab:
		if _closest_object and is_instance_valid(_closest_object.body):
			pickup_object(_closest_object)
			return

		# GXDK Advance (P62): closed on nothing; it may be about to arrive.
		_late_grab_left = late_grab_time

	# Update closest object
	var was_closest_object : GrabObject = _closest_object
	_closest_object = _get_closest()

	# GXDK Advance (P62): the closed hand got to something in time. Off (GXDKHandFocus gave the
	# hand to another function), the wait is over.
	if not enabled:
		cancel_late_grab()
	elif _late_grab_left > 0.0 and _closest_object and is_instance_valid(_closest_object.body):
		if was_closest_object and is_instance_valid(was_closest_object.body):
			_remove_highlight(was_closest_object.body)
		pickup_object(_closest_object)
		return

	if was_closest_object and _closest_object and was_closest_object.body == _closest_object.body:
		# We're done
		return

	if was_closest_object and is_instance_valid(was_closest_object.body):
		# Remove highlight
		_remove_highlight(was_closest_object.body)

	if _closest_object and is_instance_valid(_closest_object.body):
		# Add highlight
		if _closest_object.grab_point and _closest_object.grab_point.highlight_mode == 2:
			# Highlight is disabled
			return

		if _closest_object.grab_point and _closest_object.grab_point.highlight_mode == 1 and picked_up_by(_closest_object.body):
			# Don't highlight for two handed pickup
			return

		_add_highlight(_closest_object.body)


# Runs every physics frame
func _physics_process(delta):
	# Don't run in editor
	if Engine.is_editor_hint():
		return

	# Nothing picked up, no need to run this
	if not _picked_up:
		return

	# GXDK Advance (P63): what left the physics space or can't be moved any more is dropped.
	if _drop_if_unholdable():
		return

	var controller_target: Transform3D = get_controller_target()
	if controller_target == Transform3D():
		return

	# GXDK Advance (P66): the way from where the object was grabbed eases out as time passes.
	_grab_settle_left = maxf(_grab_settle_left - delta, 0.0)
	var global_target: Transform3D = controller_target * _get_held_offset().inverse()

	# GXDK Advance (P51): while a GXDKSnapZone keeps it, the zone moves it and the hand only pulls.
	# Once the zone lets it go, we hold it as anything else.
	if _holding_zone:
		if is_instance_valid(_holding_zone) and GXDKSnapZone.captured_by(_picked_up) == _holding_zone:
			return
		_holding_zone = null
		var behaviour: GXDKRigidBodyBehaviour = GXDKRigidBodyBehaviour.get_behaviour_node(_picked_up)
		_grab_as_static_body = (behaviour != null and behaviour.grab_as_static_body) \
			or (_picked_up is RigidBody3D and _picked_up.freeze)

	if _picked_up.has_method("_xr_custom_pickup_handler"):
		_custom_handled = _picked_up._xr_custom_pickup_handler(self, delta, controller_target,
			global_target)
		if _custom_handled:
			# Handled, don't run our default logic
			return

	if not _grab_as_static_body and (_picked_up is RigidBody3D or _picked_up is PhysicalBone3D):
		_handle_picked_up_dynamic(delta, controller_target, global_target)
	elif _grab_as_static_body and _xr_player_object:
		# Note, if we're using a locomotion handler, this is handled in `_process_locomotion`.
		if not GXDKLocomotionHandler.get_locomotion_handler(_xr_player_object):
			_handle_picked_up_static(delta, controller_target, global_target)


# Called when locomotion is handeld by a locomotion handler
func _process_locomotion(delta: float) -> void:
	if not _picked_up:
		# Not picked up, no need to run this.
		return
	elif not _xr_player_object:
		# No player object to run our logic on, no need to run this.
		return
	elif _drop_if_unholdable():
		# GXDK Advance (P63): a locomotion handler runs before us.
		return
	elif _picked_up.has_method("_xr_custom_pickup_handler") and _custom_handled:
		# Its custom handler handled it (returned true), no need to run this.
		return
	elif not _grab_as_static_body:
		# Hasn't picked up a static body, no need to run this.
		return

	var controller_target: Transform3D = get_controller_target()
	if controller_target == Transform3D():
		return

	_handle_picked_up_static(delta, controller_target,
		controller_target * _get_held_offset().inverse())
#endregion


#region Private functions
# The grab offset the held object follows: _grab_offset with what is left of the way from where
# the object was when grabbed. GXDK Advance (P66).
func _get_held_offset() -> Transform3D:
	if _grab_settle_left <= 0.0:
		return _grab_offset
	return _grab_offset * _grab_settle.interpolate_with(Transform3D(),
		1.0 - _grab_settle_left / _grab_settle_duration)


# false if the hand can't hold [param body]: it is out of the tree or of the physics space (as
# with PROCESS_MODE_DISABLED and the default disable mode), or it is a dynamic body that being
# disabled turned static. A paused tree does not count. GXDK Advance (P63).
static func _can_hold(body: PhysicsBody3D) -> bool:
	if not body.is_inside_tree() or not PhysicsServer3D.body_get_space(body.get_rid()).is_valid():
		return false
	if body.disable_mode != CollisionObject3D.DISABLE_MODE_MAKE_STATIC \
			or not (body is RigidBody3D or body is PhysicalBone3D):
		return true
	var node: Node = body
	while node and node.process_mode == Node.PROCESS_MODE_INHERIT:
		node = node.get_parent()
	return not node or node.process_mode != Node.PROCESS_MODE_DISABLED


# Drops what we hold if we can't hold it any more (P63), with the usual signals.
func _drop_if_unholdable() -> bool:
	if not is_instance_valid(_picked_up) or _can_hold(_picked_up):
		return false
	drop_held_object()
	return true


# Returns true if our pickup feature is attached to the left hand.
func _is_left_hand() -> bool:
	if _xr_collision_hand:
		return _xr_collision_hand.hand == 0
	elif _xr_controller:
		return _xr_controller.get_tracker_hand() == XRPositionalTracker.TRACKER_HAND_LEFT
	else:
		return false


# Get collision rids for our hand
func _get_hand_collision_rids() -> Array[RID]:
	var ret : Array[RID]
	if _xr_collision_hand:
		ret.push_back(_xr_collision_hand.get_rid())

	return ret


func _get_closest_grabpoint(body : PhysicsBody3D, hand_position : Vector3) -> GXDKGrabPoint:
	# Check any applicable grab point on the body first
	var is_left_hand : bool = _is_left_hand()
	var closest_grab_point : GXDKGrabPoint
	var closest_dist : float = 9999.99
	for child in body.get_children():
		if child is GXDKGrabPoint and child.enabled:
			var grab_point : GXDKGrabPoint = child
			if not grab_point.left_hand and is_left_hand:
				continue
			elif not grab_point.right_hand and not is_left_hand:
				continue

			var dist = (grab_point.get_hand_transform(hand_position).origin - hand_position).length_squared()
			if dist < closest_dist:
				closest_grab_point = grab_point
				closest_dist = dist

	return closest_grab_point


func _get_hand_transform_from_surface(point: Vector3, normal: Vector3) -> Transform3D:
	var t : Transform3D

	# Invert the normal if we're dealing with our left hand
	if _is_left_hand():
		normal = -normal

	t.basis.x = normal.normalized()
	t.basis.z = t.basis.x.cross(global_basis.y).normalized()
	t.basis.y = t.basis.z.cross(t.basis.x).normalized()
	t.origin = point

	# We need an offset as our collision point should be at our palm...
	t = t * Transform3D(Basis(), -detection_offset)

	return t


# Get our closest grabable object
func _get_closest() -> GrabObject:
	if not enabled:
		return null

	if not _detection_shape:
		return null

	if not _detection_query:
		return null

	var state : PhysicsDirectSpaceState3D = get_world_3d().direct_space_state

	# GXDK Advance (P43): radius and exclusions are already on the query; the result is reused.
	_detection_query.collision_mask = collision_mask
	_detection_query.transform = global_transform * Transform3D(Basis(), detection_offset)

	if not state.get_rest_info_into(_detection_query, _detection_result):
		return null
	var result := _detection_result

	var hand_normal = -global_basis.x if _is_left_hand() else global_basis.x
	if hand_normal.dot(result.normal) < 0.0:
		return null

	var collider: Node3D = instance_from_id(result.collider_id)
	if not collider or not collider is PhysicsBody3D:
		return null

	# GXDK Advance (P63): not what we would drop right away.
	if not _can_hold(collider):
		return null

	# Check if already picked up
	var by : GXDKPickup = picked_up_by(collider)
	if by:
		# Check if it's already been picked up by an exclusive grab
		var on_grab_point = by.get_picked_up_grab_point()
		if on_grab_point and on_grab_point.exclusive:
			# Can't pick this up
			return null

	# Get our grab point (if any)
	var grab_point = _get_closest_grabpoint(collider, global_position)
	if grab_point:
		if by and grab_point.exclusive:
			# Two handed not possible
			return null

	var closest: GrabObject = GrabObject.new()
	closest.body = collider
	closest.grab_point = grab_point
	closest.collision_point = result.point
	closest.collision_normal = result.normal

	return closest


# Handle moving a picked up dynamic object (RigidBody3D/PhysicalBone3D)
# In this scenario, we want to manipulate the held object
func _handle_picked_up_dynamic(delta: float, controller_target: Transform3D, global_target: Transform3D) -> void:
	# GXDK Advance (P64): nothing moves while time is stopped, and a turn of the player's body
	# made meanwhile is no angular velocity afterwards.
	if delta <= 0.0:
		if _xr_player_object:
			_was_player_basis = _xr_player_object.basis
		return

	var primary_factor: float = 1.0 if _two_hand_delay == 0.0 else let_go_factor
	_two_hand_delay = max(0.0, _two_hand_delay - delta)

	var parent_linear_velocity: Vector3 = Vector3()
	var parent_angular_velocity: Vector3 = Vector3()
	var parent_global_position: Vector3 = Vector3()
	var parent_global_basis: Basis = Basis()
	if _xr_player_object:
		parent_global_position = _xr_player_object.global_position
		parent_global_basis = _xr_player_object.global_basis
		if _xr_player_object is RigidBody3D:
			parent_linear_velocity = _xr_player_object.linear_velocity
			parent_angular_velocity = _xr_player_object.angular_velocity
		elif _xr_player_object is CharacterBody3D:
			parent_linear_velocity = _xr_player_object.velocity

			# Calculate our parents angular velocity.
			# Our characterbody also includes our physical movement and we would double account for this.
			parent_angular_velocity = GXDK.rotation_to_axis_angle(_was_player_basis, _xr_player_object.basis) / delta
			_was_player_basis = _xr_player_object.basis

	# See if our picked up object is close to a snapzone
	var closest_factor: float = 0.0
	var closest_offset: Transform3D
	var closest_snap_zone: GXDKSnapZone = GXDKSnapZone.closest_to(_picked_up)
	if closest_snap_zone:
		closest_offset = closest_snap_zone.get_closest_offset(true)
		closest_factor = clamp(1.5 - ((global_target.origin - closest_offset.origin).length() / closest_snap_zone.radius), 0.0, 1.0)

	if _is_primary:
		# Find the other hand with which we are holding this object (if any).
		# Note: If we're somehow holding an object with more than 2 hands,
		# we're not taking that into account.
		# Yes we're sadly discriminating towards extraterrestrial
		var other: GXDKPickup = picked_up_by(_picked_up, PickedUpByMode.SECONDARY)
		if other:
			# If we have a second hand, we want the relative position between
			# the two hands to define orientation.
			# Lets get info from our second hand
			# GXDK Advance (P66): the offsets the object follows while a grab settles.
			var grab_offset: Transform3D = _get_held_offset()
			var other_grab_offset: Transform3D = other._get_held_offset()
			var other_controller_target: Transform3D = other.get_controller_target()

			# Calculate the vector between the two hands in local space,
			# and in global space, and that gives us our orientation data.
			var start_vector: Vector3 = (other_grab_offset.origin - grab_offset.origin).normalized()
			var dest_vector: Vector3 = (other_controller_target.origin - controller_target.origin).normalized()
			var cross: Vector3 = start_vector.cross(dest_vector).normalized()
			var angle: float = acos(start_vector.dot(dest_vector))

			global_target.basis = Basis(cross, angle)

			# Now calculate how much our tracked hands are rotated along our destination vector
			var primary_angle = GXDK.angle_in_plane(dest_vector, global_target.basis * grab_offset.basis.y, controller_target.basis.y)
			var secondary_angle = GXDK.angle_in_plane(dest_vector, global_target.basis * other_grab_offset.basis.y, other_controller_target.basis.y)

			global_target.basis = Basis(dest_vector, (primary_angle + secondary_angle) * 0.5) * global_target.basis

			if _pivot_on_primary:
				# If we're pivoting on primary, adjust our target position accordingly.
				global_target.origin = controller_target.origin - (global_target.basis * grab_offset.origin)

		# GXDK Advance (P24): position and rotation locks of a GXDKGrabBehaviour.
		if _grab_behaviour:
			global_target = _grab_behaviour.constrain_target(global_target)

		# If we're close to a snap zone, slerp!
		if closest_snap_zone:
			global_target.basis = global_target.basis.orthonormalized().slerp(closest_offset.basis, closest_factor)

		if _picked_up is RigidBody3D or _picked_up is PhysicalBone3D:
			# Apply angular motion to picked up object.
			# We always do this on primary only!
			GXDK.apply_torque_to_target(
				delta, _picked_up, global_target.basis, primary_factor,
				parent_angular_velocity, parent_global_basis
			)
	elif _grab_behaviour:
		# GXDK Advance (P24): the secondary hand pulls within the same position locks.
		global_target = _grab_behaviour.constrain_target(global_target)

	# If we're close to a snap zone, lerp!
	if closest_snap_zone:
		global_target.origin = global_target.origin.lerp(closest_offset.origin, closest_factor)

	if not _pivot_on_primary:
		# If we're holding this with multiple hands, we apply proportionally.
		var proportion: float = 1.0 / picked_up_count(_picked_up)

		# Apply linear motion to picked up object.
		GXDK.apply_force_to_target(delta, _picked_up, global_target.origin, proportion,
			parent_linear_velocity, parent_angular_velocity, parent_global_position
		)
	elif _is_primary:
		# Apply linear motion to picked up object.
		GXDK.apply_force_to_target(delta, _picked_up, global_target.origin, primary_factor,
			parent_linear_velocity, parent_angular_velocity, parent_global_position
		)


# Handle moving a picked up static object (StaticBody3D/AnimatableBody3D) 
# In this scenario, we want to rotate/move our player
func _handle_picked_up_static(delta: float, controller_target: Transform3D, global_target: Transform3D) -> void:
	# GXDK Advance (P64): the velocity below divides by delta.
	if not _xr_player_object or delta <= 0.0:
		return

	# Find any other pickup handler that has picked up something (should be our other hand).
	var other: GXDKPickup = picked_up_by(null, PickedUpByMode.ANY, [ self ])
	if other and not _is_left_hand():
		# If both hands are holding something, we only process the left hand.
		return

	var target_rotation: Basis
	var apply_rotation: bool = true
	var lerp_factor: float = clamp(delta / _static_velocity_lerp_duration, 0.01, 1.0)

	# We'll attempt to move from our current controller position to our original position.
	var start: Transform3D = controller_target
	var dest: Transform3D = _picked_up.global_transform * _picked_up_to_org_target

	if other:
		var other_picked_up: PhysicsBody3D = other.get_picked_up()
		var other_start: Transform3D = other.get_controller_target()
		var other_dest: Transform3D = other_picked_up.global_transform * other._picked_up_to_org_target

		# Find halfway points.
		start.origin = (start.origin + other_start.origin) * 0.5
		dest.origin = (dest.origin + other_dest.origin) * 0.5

		# Use the angle between our hands to create our start orientation.
		start.basis.y = _xr_player_object.basis.y
		start.basis.x = other_start.origin - start.origin
		start.basis.x = (start.basis.x - start.basis.x.project(start.basis.y))
		if start.basis.x.length_squared() < 0.0001:
			# Must be parallel to our y vector, we can't determine a rotation
			apply_rotation = false
		else:
			start.basis.x = start.basis.x.normalized()
			start.basis.z = start.basis.x.cross(start.basis.y).normalized()

		# And the same for our destination orientation.
		dest.basis.y = _xr_player_object.basis.y
		dest.basis.x = other_dest.origin - dest.origin
		dest.basis.x = (dest.basis.x - dest.basis.x.project(dest.basis.y))
		if dest.basis.x.length_squared() < 0.0001:
			# Must be parallel to our y vector, we can't determine a rotation
			apply_rotation = false
		else:
			dest.basis.x = dest.basis.x.normalized()
			dest.basis.z = dest.basis.x.cross(dest.basis.y).normalized()

		if apply_rotation:
			target_rotation = dest.basis * start.basis.inverse()
	else:
		target_rotation = dest.basis * start.basis.inverse()

	# Apply our results based on our primary hand
	if _xr_player_object is RigidBody3D:
		# This needs testing, we currently don't have a demo using RigidBody3D...
		# Might need to limit rotation around the rigidbody Y axis as well.

		if apply_rotation:
			# Apply our rotation to our target
			var target_basis = target_rotation * _xr_player_object.global_basis

			# Rotating the player will change our start position. We need to adjust!
			start.origin = _xr_player_object.global_position + ((start.origin - _xr_player_object.global_position) * target_rotation)

			# Apply torque to player object
			GXDK.apply_torque_to_target(delta, _xr_player_object, target_basis)

		# Apply forces to player object
		GXDK.apply_force_to_target(delta, _xr_player_object, _xr_player_object.global_position + dest.origin - start.origin)
	elif _xr_player_object is CharacterBody3D:
		if apply_rotation:
			# Apply our rotation to our target
			var target_basis = target_rotation * _xr_player_object.global_basis

			# Restrict rotation to be around our character bodies up vector
			target_basis.y = _xr_player_object.global_basis.y
			target_basis.x = (target_basis.x - target_basis.x.project(target_basis.y)).normalized()
			target_basis.z = target_basis.x.cross(target_basis.y)

			target_basis = _xr_player_object.global_basis.slerp(target_basis, lerp_factor)

			var actual_rotation = _xr_player_object.global_basis.inverse() * target_basis

			# We don't have a function to rotate with collision detection, so just apply
			_xr_player_object.global_basis = target_basis

			# Rotating the player will change our start position. We need to adjust!
			start.origin = _xr_player_object.global_position + ((start.origin - _xr_player_object.global_position) * actual_rotation)

		# And adjust linear velocity of player object
		var movement = dest.origin - start.origin
		var required_linear_velocity: Vector3 = movement / delta
		_xr_player_object.velocity = lerp(_xr_player_object.velocity, required_linear_velocity, lerp_factor)


# Highlight meshes on this node
func _highlight_meshes(node : Node3D) -> Dictionary[MeshInstance3D, Material]:
	var ret : Dictionary[MeshInstance3D, Material]

	if node.has_method("get_highlight_meshes"):
		var mesh_instances : Array[MeshInstance3D] = node.get_highlight_meshes()
		for mesh_instance : MeshInstance3D in mesh_instances:
			ret[mesh_instance] = mesh_instance.material_overlay
			GXDKHighlight.add(&"GXDKPickup", mesh_instance, _highlight_material)
	else:
		for child in node.get_children():
			if child.is_in_group("gxdk_no_highlight"):
				# Don't process this node for highlights
				continue

			if child is MeshInstance3D:
				var mesh_instance : MeshInstance3D = child
				if mesh_instance.visible:
					ret[mesh_instance] = mesh_instance.material_overlay
					GXDKHighlight.add(&"GXDKPickup", mesh_instance, _highlight_material)

			if child is Node3D and not child is PhysicsBody3D:
				# Find mesh instances any level deep, but not into a new physics body
				var dic : Dictionary[MeshInstance3D, Material] = _highlight_meshes(child)
				ret.merge(dic)

	return ret


# Add highlight to this object.
# If there is already a highlight, we add ourself.
func _add_highlight(node : Node3D):
	if _highlighted_bodies.has(node):
		if not _highlighted_bodies[node].pickups.has(self):
			_highlighted_bodies[node].pickups.push_back(self)
		return

	var highlight : HighlightedBody = HighlightedBody.new()
	highlight.original_materials = _highlight_meshes(node)
	highlight.pickups.push_back(self)
	_highlighted_bodies[node] = highlight


# Remove highlight from this object.
# If other pickups are highlighting this object, we only remove ourselves.
func _remove_highlight(node : Node3D):
	if _highlighted_bodies.has(node):
		if _highlighted_bodies[node].pickups.has(self):
			_highlighted_bodies[node].pickups.erase(self)

		if _highlighted_bodies[node].pickups.is_empty():
			for mesh_instance in _highlighted_bodies[node].original_materials:
				if is_instance_valid(mesh_instance) and is_instance_valid(_highlighted_bodies[node]):
					GXDKHighlight.remove(&"GXDKPickup", mesh_instance)

			_highlighted_bodies.erase(node)


# Returns [code]true[/code] if we have tracking data for our hand
func _have_tracking_data() -> bool:
	if _xr_collision_hand:
		return _xr_collision_hand.get_has_tracking_data()
	elif _xr_controller:
		return _xr_controller.get_has_tracking_data()
	else:
		return false


# Get the pose used for tracking
func _get_pose() -> XRPose:
	if _xr_collision_hand:
		return _xr_collision_hand.get_pose()
	elif _xr_controller:
		return _xr_controller.get_pose()
	else:
		return null


# Returns our grab input
func _get_grab_value() -> float:
	if _xr_collision_hand:
		var input : Variant = _xr_collision_hand.get_input(grab_action)
		if input:
			var value : float = input
			return value
	elif _xr_controller:
		return _xr_controller.get_float(grab_action)

	return 0.0


# Called when the hand mesh of our related GXDKCollisionHand changes
func _on_hand_mesh_changed() -> void:
	_on_skeleton_updated()


# Called when the hand skeleton of our related GXDKCollisionHand changes
func _on_skeleton_updated() -> void:
	if not _xr_collision_hand:
		return

	if _updating_transform:
		return

	_updating_transform = true

	transform = _xr_collision_hand.get_bone_transform("LeftMiddleMetacarpal" if _xr_collision_hand.hand == 0 else "RightMiddleMetacarpal")

	_updating_transform = false
#endregion
