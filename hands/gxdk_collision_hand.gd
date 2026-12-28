#-------------------------------------------------------------------------------
# gxdk_collision_hand.gd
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
class_name GXDKCollisionHand
extends RigidBody3D

## GXDK Collision Hand Container Script
##
## This script implements logic for collision hands.
## It encompasses all logic for showing an articulated hand mesh,
## handles its animations, and most importantly, collisions.

#region Signals
## Emitted when a new hand mesh was loaded
signal hand_mesh_changed

## Emitted when the skeleton is updated
signal skeleton_updated

## Emitted when a button on this tracker is pressed. Note that many XR runtimes allow other inputs to be mapped to buttons.
signal button_pressed(action_name: String)

## Emitted when a button on this tracker is released.
signal button_released(action_name: String)

## Emitted when a trigger or similar input on this tracker changes value.
signal input_float_changed(action_name: String, value: float)

## Emitted when a thumbstick or thumbpad on this tracker moves.
signal input_vector2_changed(action_name: String, vector: Vector2)
#endregion

## Modes for collision hand
enum CollisionHandMode {
	## Hand is disabled and must be moved externally
	DISABLED,

	## Hand teleports to target
	TELEPORT,

	## Hand collides with world (based on mask)
	COLLIDE
}


# How much displacement is required for the hand to start orienting to a surface
const ORIENT_DISPLACEMENT := 0.05

#region Export variables
## Properties related to tracking
@export_group("Tracking")

## Which hand are we tracking?
@export_enum("Left","Right") var hand : int = 0:
	set(value):
		hand = value
		if is_inside_tree():
			_update_hand_meshes()

			if not Engine.is_editor_hint():
				_update_trackers()
				_update_hand_motion_range()

## Set the tracked hand motion range (if supported).
## Note, this is a global setting per hand.
## Having multiple collision hand nodes for the same hand
## will result in the latest hand being configured defining
## this behavior.
@export_enum("Full", "Controller") var hand_motion_range = 0:
	set(value):
		hand_motion_range = value
		if is_inside_tree() and not Engine.is_editor_hint():
			_update_hand_motion_range()


## If true we don't use hand tracking data directly but attempt
## to keep our hand mesh dimensions and only apply rotations.
##
## This is important if we use the pose system when picking items
## up or if we're using a fixed sized avatar.
@export var keep_bone_length: bool = true:
	set(value):
		keep_bone_length = value
		if _hand_modifier:
			_hand_modifier.keep_bone_length = keep_bone_length


## Set finger poses
## A target override with finger poses takes precedence over these,
## see [method add_target_override].
@export var finger_poses: GXDKFingerPoses:
	set(value):
		finger_poses = value
		if _finger_pose_modifier:
			_update_finger_poses()


## Set open finger poses
## Set these for adjusting finger position
## based on trigger input (index finger only)
## and/or grip input (little, ring and middle fingers)
@export var open_finger_poses: GXDKFingerPoses:
	set(value):
		open_finger_poses = value
		if _finger_pose_modifier:
			_update_finger_poses()


## Fallback settings used if hand tracking isn't available.
@export_subgroup("Fallback", "fallback")

## The fallback pose actions to use, in order of checking.
@export var fallback_pose_actions : Array[String] = [ "palm_pose", "grip" ]

## The fallback offset position to apply.
@export var fallback_offset_position : Vector3

## The fallback offset rotation to apply.
@export_custom(PROPERTY_HINT_RANGE, "-360,360,0.1,or_less,or_greater,radians_as_degrees") \
	var fallback_offset_rotation : Vector3

## Trigger action for our fallback
@export var trigger_action : String = "trigger"

## Degrees to which to curl our index finger.
@export_range(0.0, 90.0, 1.0, "radians_as_degrees") var trigger_curl : float = deg_to_rad(45.0)

## Grip action for our fallback
@export var grip_action : String = "grip"

## Degrees to which to curl our bottom 3 fingers.
@export_range(0.0, 90.0, 1.0, "radians_as_degrees") var grip_curl : float = deg_to_rad(70.0)

## Properties related to physics
@export_group("Physics")

## Controls the hand collision mode
@export var mode : CollisionHandMode = CollisionHandMode.COLLIDE:
	set(value):
		mode = value
		notify_property_list_changed()

## Distance to teleport hands
@export var teleport_distance : float = 1.0

## Drop held object if teleport distance is reached?
@export var drop_on_teleport : bool = true

## Properties related to physical appearance
@export_group("Appearance")

## Specify an alternative hand scene to use instead of our built-in hand.
## Must be a proper Godot humanoid hand with Skeleton3D but without physics.
@export var alternative_hand_scene : PackedScene:
	set(value):
		alternative_hand_scene = value
		if is_inside_tree():
			_update_hand_meshes()

			if not Engine.is_editor_hint():
				_update_trackers()

## If [code]true[/code], we show our hand mesh.
## This has no effect on collisions or tracking.
@export var show_hand_mesh : bool = true:
	set(value):
		show_hand_mesh = value

		if _hand_mesh:
			# GXDK Advance (P36): not while another node draws this hand.
			_hand_mesh.visible = show_hand_mesh and not are_visuals_hidden()

## If [code]true[/code], we show a ghost hand if hand placement doesn't match.
@export var enable_ghost_hand : bool = true

## Override the material of the hand
@export var material_override : Material:
	set(value):
		material_override = value

		if _hand_mesh:
			_update_hand_material(_hand_mesh, material_override, true)

@export var debug_color : Color = Color(Color.RED, 0.9):
	set(value):
		debug_color = value
		if _palm_collision_shape:
			_palm_collision_shape.debug_color = debug_color

		for bone in _digit_collision_shapes:
			if _digit_collision_shapes[bone]:
				_digit_collision_shapes[bone].debug_color = debug_color
#endregion

## Aim ray of this hand ([Transform3D], -Z is the direction) relative to
## [method get_tracked_transform], so it moves with the physical hand; [code]null[/code] without
## one. The [GXDKHandAttachment]s with [member GXDKHandAttachment.follow_hand_aim]
## ([GXDKPointer], [GXDKTeleport]) follow it instead of their bone. [GXDKTrackedHandInput] sets
## it with hand tracking. GXDK Advance (P25).
var aim_transform : Variant = null

## Target-override class
class TargetOverride:
	## Target of the override
	var target : Node3D

	## Target priority
	var priority : int

	## Target offset
	var offset : Transform3D

	## Finger poses while this override is active (optional)
	var finger_poses : GXDKFingerPoses

	## Open finger poses while this override is active (optional)
	var open_finger_poses : GXDKFingerPoses

	## Target-override constructor
	func _init(t : Node3D, p : int, o : Transform3D = Transform3D(), \
		fp : GXDKFingerPoses = null, ofp : GXDKFingerPoses = null):
		target = t
		priority = p
		offset = o
		finger_poses = fp
		open_finger_poses = ofp


#region Private Variables
# Trackers used
var _hand_tracker: XRHandTracker
var _hand_skeleton: Skeleton3D
var _ghost_skeleton: Skeleton3D
var _controller_tracker: XRControllerTracker
var _pickup: GXDKPickup
var _parent_body: CollisionObject3D
var _was_parent_basis: Basis

# Sorted stack of TargetOverride
var _target_overrides: Array[TargetOverride]

# Current target override
var _target_override: Node3D

# Current target offset
var _target_offset: Transform3D

# Hand meshes
var _hand_mesh: Node3D
var _ghost_mesh: Node3D
var _missing_bones: PackedStringArray
var _tween: Tween

# Skeleton collisions
var _hand_tracking_parent: XRNode3D
var _palm_collision_shape: CollisionShape3D
var _digit_collision_shapes: Dictionary[String, CollisionShape3D]

# Hand pose modifier
var _hand_modifier: GXDKHandModifier3D

# Finger pose modifier
var _finger_pose_modifier: GXDKFingerPosesModifier3D

# GXDK Advance (P25): inputs set from code
var _virtual_inputs: Dictionary = {}

# GXDK Advance (P36): instance ids of the nodes that draw this hand in its place
var _visual_hiders: PackedInt64Array = []

# GXDK Advance (P44): bone tables built when a skeleton changes, not every frame (fork issue #84).
# Orientation of a bone of the left and of the right hand in Godot's axes (get_bone_transform).
var _orient_to_godot_left : Basis = Basis.from_euler(Vector3(0.5 * PI, 0.5 * -PI, 0.0))
var _orient_to_godot_right : Basis = Basis.from_euler(Vector3(0.5 * PI, PI, 0.5 * PI))

# Bone index of each bone name of _hand_skeleton, and the skeleton (and version) it was built for.
var _hand_bone_indices : Dictionary[String, int] = {}
var _hand_bones_skeleton : int = 0
var _hand_bones_version : int = -1

# Collision shape of each bone of _ghost_skeleton: _palm_collision_shape where _ghost_bone_palm
# is true, else a digit shape or null; and the skeleton (version and hand) it was built for.
var _ghost_bone_palm : Array[bool] = []
var _ghost_bone_digits : Array[CollisionShape3D] = []
var _ghost_bones_skeleton : int = 0
var _ghost_bones_version : int = -1
var _ghost_bones_hand : int = -1

# Basis of fallback_offset_rotation, and the rotation it was built from.
var _fallback_offset_basis : Basis
var _fallback_offset_euler : Vector3
var _fallback_offset_valid : bool = false
#endregion


#region Public API
## Return a XR collision hand ancestor
static func get_xr_collision_hand(p_node : Node3D) -> GXDKCollisionHand:
	var parent = p_node.get_parent()
	while parent:
		if parent is GXDKCollisionHand:
			return parent

		parent = parent.get_parent()

	# Not found
	return null


## Returns the collision parent object for this collision hand.
## Assumed to be the players body.
func get_collision_parent() -> CollisionObject3D:
	var parent = get_parent()
	while parent:
		if parent is CollisionObject3D:
			return parent
		parent = parent.get_parent()

	return null
#endregion


#region Public Action API
## Returns true if hand tracking API is used
func get_is_hand_tracking() -> bool:
	if _hand_tracker and _hand_tracker.has_tracking_data:
		return true

	return false


## Returns the hand tracker if active
func get_hand_tracker() -> XRHandTracker:
	if _hand_tracker and _hand_tracker.has_tracking_data:
		return _hand_tracker

	return null


## Returns the pose object that handles our tracking.
func get_pose() -> XRPose:
	if _hand_tracker:
		var pose : XRPose = _hand_tracker.get_pose("default")
		if pose:
			return pose

	if _controller_tracker:
		for fallback_pose_action in fallback_pose_actions:
			var pose : XRPose = _controller_tracker.get_pose(fallback_pose_action)
			if pose:
				return pose

	return null


## Returns [code]true[/code] if we have tracking data for this hand
func get_has_tracking_data() -> bool:
	var pose = get_pose()
	if pose:
		return pose.has_tracking_data

	return false


## Get our (adjusted) transform from our tracking system.
func get_tracked_transform(as_global : bool = true) -> Transform3D:
	var parent_transform : Transform3D = Transform3D()
	if as_global:
		var parent : Node3D = get_parent()
		if parent:
			parent_transform = parent.global_transform
	
	# Give priority to our hand tracker.
	if _hand_tracker:
		var pose : XRPose = _hand_tracker.get_pose("default")
		if pose and pose.has_tracking_data:
			return parent_transform * pose.get_adjusted_transform()

	# Check our controller tracker.
	if _controller_tracker:
		for fallback_pose_action in fallback_pose_actions:
			var pose : XRPose = _controller_tracker.get_pose(fallback_pose_action)
			if pose and pose.has_tracking_data:
				# TODO: if fallback_pose_action == "grip_pose" must adjust angle!!

				var target : Transform3D
				# GXDK Advance (P44): built again only when the rotation changes (inline: a call
				# would cost more than Basis.from_euler).
				if not _fallback_offset_valid or fallback_offset_rotation != _fallback_offset_euler:
					_fallback_offset_euler = fallback_offset_rotation
					_fallback_offset_basis = Basis.from_euler(fallback_offset_rotation)
					_fallback_offset_valid = true
				target.basis = _fallback_offset_basis
				target.origin = fallback_offset_position
				return parent_transform * pose.get_adjusted_transform() * target

	return Transform3D()


## Get the transform for the given pose action of the normal tracker
func get_pose_transform(pose_action : String) -> Transform3D:
	if _controller_tracker and _hand_tracker:
		var controller_pose : XRPose = _controller_tracker.get_pose(pose_action)
		if controller_pose:
			var hand_pose : XRPose = get_pose()
			if hand_pose:
				# Use our hand controller pose
				var hand_transform : Transform3D = hand_pose.get_adjusted_transform()
				if !get_is_hand_tracking():
					var offset : Transform3D
					offset.basis = Basis.from_euler(fallback_offset_rotation)
					offset.origin = fallback_offset_position
					hand_transform = hand_transform * offset

				return hand_transform.inverse() * controller_pose.get_adjusted_transform()

	return Transform3D()


## Returns value for an associated action
## GXDK Advance (P25): combined with the value set with [method set_virtual_input].
func get_input(action_name) -> Variant:
	var value : Variant = null
	if _controller_tracker:
		value = _controller_tracker.get_input(action_name)

	if _virtual_inputs.has(action_name):
		value = _combine_input(value, _virtual_inputs[action_name])

	return value


## Sets an input of this hand from code: a hand tracking pinch or pose, a test. [code]null[/code]
## removes it. [method get_input] returns it combined with the controller's value (either bool,
## the larger float, the longer [Vector2]) and the hand emits [signal button_pressed],
## [signal button_released], [signal input_float_changed] or [signal input_vector2_changed]
## when the combined value changes. GXDK Advance (P25).
func set_virtual_input(action_name: String, value: Variant) -> void:
	if value == null and not _virtual_inputs.has(action_name):
		return

	var before : Variant = get_input(action_name)
	if value == null:
		_virtual_inputs.erase(action_name)
	else:
		_virtual_inputs[action_name] = value
	_emit_input_change(action_name, before, get_input(action_name))


## This will tween our hand from the given location to our current location.
## We do so by adjusting the hand mesh position, not the location of our root node.
func tween_hand_from_location(global_from: Transform3D, duration: float = 0.1) -> void:
	if _hand_mesh:
		# Now position our hand mesh where our hand was
		_hand_mesh.global_transform = global_from

		# And tween our hand mesh,
		# this should animate our hand moving to where we've grabbed it
		# while at the same time we pull our grabbed object to where our
		# hand is tracking 
		if _tween:
			_tween.kill()

		_tween = _hand_mesh.create_tween()

		# Now tween
		_tween.tween_property(_hand_mesh, "transform", Transform3D(), duration)


## Reset our tween that animates our hand position
func reset_tween() -> void:
	if _tween:
		_tween.kill()
		_tween = null

	if _hand_mesh:
		_hand_mesh.transform = Transform3D()


## Trigger a haptic pulse on this controller
## Specific to OpenXR:
## - Frequence of 0.0 choses an optimal frequency for a short pulse
## - Duration of -1 choses an optimal duration for a short pulse
func trigger_haptic_pulse(action_name: String, frequency: float = 0.0, amplitude: float = 1.0, duration_sec: float = -1, delay_sec: float = 0):
	var xr_interface = XRServer.primary_interface
	if xr_interface and _controller_tracker:
		xr_interface.trigger_haptic_pulse(action_name, _controller_tracker.name, frequency, amplitude, duration_sec, delay_sec)
#endregion


#region Public Target Override API
## This function adds a target override. The collision hand will attempt to
## move to the highest priority target, or the [XRController3D] if no override
## is specified.
## [param p_finger_poses] and [param p_open_finger_poses] optionally set the
## finger poses while this override is active. The highest priority override
## with finger poses wins over [member finger_poses] and [member open_finger_poses].
## If an override for [param target] already exists and no finger poses are
## given, its finger poses are kept (so the offset can be updated on its own),
## unless [param p_keep_finger_poses] is false: then they are cleared.
func add_target_override(target : Node3D, priority : int, offset : Transform3D = Transform3D(), \
	p_finger_poses : GXDKFingerPoses = null, p_open_finger_poses : GXDKFingerPoses = null, \
	p_keep_finger_poses : bool = true) -> void:
	# Keep the finger poses of an existing override for this target
	if p_keep_finger_poses and not p_finger_poses and not p_open_finger_poses:
		for o in _target_overrides:
			if o.target == target:
				p_finger_poses = o.finger_poses
				p_open_finger_poses = o.open_finger_poses
				break

	# Remove any existing target override from this source
	var modified := _remove_target_override(target)

	# Insert the target override
	_insert_target_override(target, priority, offset, p_finger_poses, p_open_finger_poses)
	modified = true

	# Update the target
	if modified:
		_update_target()


## This function remove a target override.
func remove_target_override(target : Node3D) -> void:
	# Remove the target override
	var modified := _remove_target_override(target)

	# Update the pose
	if modified:
		_update_target()


## Returns the target overrides of this hand as dictionaries with [code]target[/code] and
## [code]priority[/code], from the highest priority (the active one) to the lowest.
## GXDK Advance (P23).
func get_target_overrides() -> Array[Dictionary]:
	var result : Array[Dictionary] = []
	for o in _target_overrides:
		if is_instance_valid(o.target):
			result.push_back({ "target": o.target, "priority": o.priority })
	return result


## Returns the finger poses applied to the hand: those of the highest priority
## target override that has finger poses, or [member finger_poses].
func get_current_finger_poses() -> GXDKFingerPoses:
	var override : TargetOverride = _get_finger_poses_override()
	return override.finger_poses if override else finger_poses


## Returns the open finger poses applied to the hand, see [method get_current_finger_poses].
func get_current_open_finger_poses() -> GXDKFingerPoses:
	var override : TargetOverride = _get_finger_poses_override()
	return override.open_finger_poses if override else open_finger_poses
#endregion


#region Public Skeleton API
## Return a string of bone names for our collision hand
func get_concatenated_bone_names() -> String:
	if not _hand_mesh:
		return ""

	var skeleton : Skeleton3D = _get_skeleton_node(_hand_mesh)
	if not skeleton:
		return ""

	return skeleton.get_concatenated_bone_names()


## Get the transform of the given bone local to our collision hand
func get_bone_transform(bone_name : String) -> Transform3D:
	if not _hand_mesh:
		return Transform3D()

	# GXDK Advance (P44): the skeleton found when the hand mesh was loaded and a table of its
	# bones, not a search of the mesh's tree and find_bone() on every call (fork issue #84).
	if not is_instance_valid(_hand_skeleton):
		return Transform3D()

	var bone_idx = _find_hand_bone(bone_name)
	if bone_idx == -1:
		if not _missing_bones.has(bone_name):
			_missing_bones.push_back(bone_name)
			push_error("Bone %s is not part of the hand skeleton." % [ bone_name ])
		return Transform3D()

	var bone_transform : Transform3D = _hand_skeleton.get_bone_global_pose(bone_idx)

	var orient_to_godot : Basis = _orient_to_godot_left if hand==0 else _orient_to_godot_right
	var bone_offset : Transform3D = Transform3D(orient_to_godot, Vector3())

	return bone_transform * bone_offset
#endregion


#region Private Property Update Functions
# Check if we need different trackers
func _update_trackers():
	var new_hand_tracker : XRHandTracker = \
		XRServer.get_tracker("/user/hand_tracker/left" if hand == 0 else "/user/hand_tracker/right")
	if _hand_tracker != new_hand_tracker:
		# Just assign it
		_hand_tracker = new_hand_tracker

	var new_controller_tracker : XRControllerTracker = \
		XRServer.get_tracker("left_hand" if hand == 0 else "right_hand")
	if _controller_tracker != new_controller_tracker:
		if _controller_tracker:
			_controller_tracker.button_pressed.disconnect(_on_button_pressed)
			_controller_tracker.button_released.disconnect(_on_button_released)
			_controller_tracker.input_float_changed.disconnect(_on_input_float_changed)
			_controller_tracker.input_vector2_changed.disconnect(_on_input_vector2_changed)

		_controller_tracker = new_controller_tracker
		if _controller_tracker:
			_controller_tracker.button_pressed.connect(_on_button_pressed)
			_controller_tracker.button_released.connect(_on_button_released)
			_controller_tracker.input_float_changed.connect(_on_input_float_changed)
			_controller_tracker.input_vector2_changed.connect(_on_input_vector2_changed)


func _update_hand_motion_range():
	var openxr_interface : OpenXRInterface = XRServer.find_interface("OpenXR")
	if openxr_interface and openxr_interface.is_initialized():
		var openxr_hand = OpenXRInterface.HAND_LEFT if hand == 0 else OpenXRInterface.HAND_RIGHT
		var openxr_motion_range : OpenXRInterface.HandMotionRange
		match hand_motion_range:
			0: openxr_motion_range = OpenXRInterface.HAND_MOTION_RANGE_UNOBSTRUCTED
			1: openxr_motion_range = OpenXRInterface.HAND_MOTION_RANGE_CONFORM_TO_CONTROLLER
			_: openxr_motion_range = OpenXRInterface.HAND_MOTION_RANGE_UNOBSTRUCTED

		openxr_interface.set_motion_range(openxr_hand, openxr_motion_range)
#endregion


#region Private Godot Node Functions
# Validate our properties
func _validate_property(property: Dictionary):
	# Always hide these built in properties as we control them
	if property.name in [
		"process_physics_priority",
		"gravity_scale",
		"continuous_cd",
		"custom_integrator",
		"freeze",
		"center_of_mass_mode",
		"center_of_mass",
		"inertia"
	]:
		property.usage = PROPERTY_USAGE_NONE

	if mode != CollisionHandMode.COLLIDE and property.name in [\
		"teleport_distance",
		"drop_on_teleport",
	]:
		property.usage = PROPERTY_USAGE_NONE


# Called when we're added to our scene tree
func _enter_tree():
	GXDKTeleport.register_on_teleport(_on_player_teleported)


# Called when the node enters the scene tree for the first time.
func _ready():
	_palm_collision_shape = CollisionShape3D.new()
	_palm_collision_shape.name = "PalmCol"
	_palm_collision_shape.shape = preload("res://addons/gxdk_advance/hands/gxdk_hand_palm.shape")
	# This probably needs to be set based on left or right hand
	_palm_collision_shape.rotation_degrees = Vector3(0.0, 90, 90)
	_palm_collision_shape.debug_color = debug_color
	add_child(_palm_collision_shape, false, Node.INTERNAL_MODE_BACK)

	# Hardcode these values
	gravity_scale = 1.0
	continuous_cd = true
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, 0.0, 0.0)
	inertia = Vector3(0.01, 0.01, 0.01)
	# inertia = Vector3(0.0, 0.0, 0.0)

	# Init our hand meshes
	_update_hand_meshes()

	if Engine.is_editor_hint():
		return

	# Disconnect from parent transform as we move to it in the physics step,
	# and boost the physics priority above any grab-drivers or hands.
	top_level = true
	process_physics_priority = -90

	_parent_body = get_collision_parent()
	if _parent_body:
		# Hands shouldn't collide with a parent collision object
		add_collision_exception_with(_parent_body)
		_parent_body.add_collision_exception_with(self)

	var parent : Node3D = get_parent()
	if parent:
		# Store this just in case we need to calculate our parents rotational velocity.
		_was_parent_basis = parent.global_basis

	# If we have a pickup function, get it
	_pickup = GXDKPickup.get_pickup(self)

	# Make sure our trackers are and stay correct
	_update_trackers()
	XRServer.tracker_added.connect(_on_tracker_signal)
	XRServer.tracker_removed.connect(_on_tracker_signal)
	XRServer.tracker_updated.connect(_on_tracker_signal)

	# Update our hand motion range
	_update_hand_motion_range()

	# Update the target
	_update_target()


# Called when we're removed to our scene tree
func _exit_tree():
	GXDKTeleport.unregister_on_teleport(_on_player_teleported)


# GXDK Advance (P41): the hand is freed. The parent body would keep the exception with its RID
# and every get_collision_exceptions() on it (GXDKRaycastBody, GXDKPhysicalMovementHandler) would
# log an engine error each frame.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_parent_body) \
			and _parent_body is PhysicsBody3D:
		(_parent_body as PhysicsBody3D).remove_collision_exception_with(self)


# Handle physics processing
func _physics_process(delta):
	if Engine.is_editor_hint():
		return

	var parent_transform : Transform3D = Transform3D()
	var parent : Node3D = get_parent()
	if parent:
		parent_transform = parent.global_transform 

	# Handle DISABLED.
	if mode == CollisionHandMode.DISABLED:
		freeze = true
		_was_parent_basis = parent_transform.basis
		return

	var target : Transform3D = get_tracked_transform()

	# Ignore when controller is not tracking (ident transform is very unlikely if we are).
	if target == Transform3D():
		freeze = true
		return

	# Always place our ghost mesh at our tracked location.
	if _ghost_mesh:
		_ghost_mesh.global_transform = target

	# If we have a target override, just place it there!
	if _target_override:
		freeze = true
		global_transform = _target_override.global_transform * _target_offset
		_was_parent_basis = parent_transform.basis
		return

	# Handle TELEPORT
	if mode == CollisionHandMode.TELEPORT:
		freeze = true
		global_transform = target
		_was_parent_basis = parent_transform.basis
		return

	# Handle too far from target.
	if global_position.distance_to(target.origin) > teleport_distance:
		# TODO: This should move to our pickup logic now that positioning
		# is handled there.
		if drop_on_teleport and _pickup:
			# If we're holding something, drop it!
			_pickup.drop_held_object()

		freeze = true
		global_transform = target
		_was_parent_basis = parent_transform.basis
		return

	# We got this far, make sure we're unfrozen and let Godot position our hand.
	# Note, if we've picked something up and apply forces to the picked up object,
	# we want to keep our hands frozen.
	if freeze:
		freeze = false
		linear_velocity = Vector3()
		angular_velocity = Vector3()

	# Get information about our parent body velocities
	var parent_linear_velocity : Vector3 = Vector3()
	var parent_angular_velocity : Vector3 = Vector3()
	var parent_global_position : Vector3 = Vector3()
	var parent_global_basis : Basis = Basis()
	if _parent_body:
		parent_global_position = _parent_body.global_position
		parent_global_basis = _parent_body.global_basis
		if _parent_body is RigidBody3D:
			parent_linear_velocity = _parent_body.linear_velocity
			parent_angular_velocity = _parent_body.angular_velocity
		elif _parent_body is CharacterBody3D:
			parent_linear_velocity = _parent_body.velocity

			# Calculate our parents angular velocity.
			# Our characterbody also includes our physical movement and we would double account for this.
			# GXDK Advance (P64): no velocity with a delta of 0 (Engine.time_scale 0).
			if delta > 0.0:
				parent_angular_velocity = GXDK.rotation_to_axis_angle(
					_was_parent_basis, parent_transform.basis) / delta

	# TODO: If physics runs at a higher update rate than we get tracking,
	# we should adjust our proportional value accordingly.

	# Apply linear motion to hands.
	GXDK.apply_force_to_target(delta, self, target.origin,
		1.0, parent_linear_velocity, parent_angular_velocity, parent_global_position
	)

	# Apply angular motion to hands.
	GXDK.apply_torque_to_target(
		delta, self, target.basis, 1.0, parent_angular_velocity, parent_global_basis
	)

	# Remember this in case we need it
	_was_parent_basis = parent_transform.basis


func _process(_delta):
	if Engine.is_editor_hint():
		return

	# Our hand should now be positioned so we can do our ghost logic.
	if _ghost_mesh:
		_ghost_mesh.visible = false
		# GXDK Advance (P36): not while another node draws this hand.
		if enable_ghost_hand and not are_visuals_hidden():
			if (_ghost_mesh.global_position - _hand_mesh.global_position).length() > 0.005:
				_ghost_mesh.visible = true
			else:
				if (_ghost_mesh.global_basis * _hand_mesh.global_basis.inverse()) \
					.get_rotation_quaternion().get_angle() > deg_to_rad(15.0):
					_ghost_mesh.visible = true

	# Adjust for world scale
	var world_scale = XRServer.world_scale
	if _ghost_mesh.visible:
		_ghost_mesh.scale = Vector3(world_scale, world_scale, world_scale)
	if _hand_mesh.visible:
		_hand_mesh.scale = Vector3(world_scale, world_scale, world_scale)
#endregion


#region Private Target Override Functions
# This function inserts a target override into the overrides list by priority
# order.
func _insert_target_override( \
	target : Node3D, priority : int, offset : Transform3D = Transform3D(), \
	p_finger_poses : GXDKFingerPoses = null, p_open_finger_poses : GXDKFingerPoses = null \
	) -> void:
	# Construct the target override
	var override := TargetOverride.new(target, priority, offset, p_finger_poses, p_open_finger_poses)

	# Iterate over all target overrides in the list
	for pos in _target_overrides.size():
		# Get the target override
		var o : TargetOverride = _target_overrides[pos]

		# Insert as early as possible to not invalidate sorting
		if o.priority <= priority:
			_target_overrides.insert(pos, override)
			return

	# Insert at the end
	_target_overrides.push_back(override)


# This function removes a target from the overrides list
func _remove_target_override(target : Node) -> bool:
	var pos := 0
	var length := _target_overrides.size()
	var modified := false

	# Iterate over all pose overrides in the list
	while pos < length:
		# Get the target override
		var o : TargetOverride = _target_overrides[pos]

		# Check for a match
		if o.target == target:
			# Remove the override
			_target_overrides.remove_at(pos)
			modified = true
			length -= 1
		else:
			# Advance down the list
			pos += 1

	# Return the modified indicator
	return modified


# This function updates the target for hand movement.
func _update_target() -> void:
	# Assume no current override.
	_target_override = null
	_target_offset = Transform3D()

	# Use first target override if specified
	if _target_overrides.size():
		_target_override = _target_overrides[0].target
		_target_offset = _target_overrides[0].offset

		if mode != CollisionHandMode.DISABLED:
			# Reposition to our target override
			global_transform = _target_override.global_transform * _target_offset

	# Finger poses may come from our target overrides
	_update_finger_poses()


# Returns the highest priority target override with finger poses (or null)
func _get_finger_poses_override() -> TargetOverride:
	for o in _target_overrides:
		if o.finger_poses or o.open_finger_poses:
			return o

	return null


# This function applies the current finger poses to our finger poses modifier.
func _update_finger_poses() -> void:
	if not _finger_pose_modifier:
		return

	_finger_pose_modifier.finger_poses = get_current_finger_poses()
	_finger_pose_modifier.open_finger_poses = get_current_open_finger_poses()
#endregion


#region Private Hand Mesh Functions
# Find the skeleton node child
func _get_skeleton_node(p_node : Node) -> Skeleton3D:
	for child in p_node.get_children():
		if child is Skeleton3D:
			return child

		var ret : Skeleton3D = _get_skeleton_node(child)
		if ret:
			return ret

	return null


# Add modifier nodes to our hand meshes
func _add_hand_modifiers(p_hand_mesh : Node3D) -> void:
	var skeleton_node = _get_skeleton_node(p_hand_mesh)
	if not skeleton_node:
		push_error("Couldn't locate skeleton node for " + name)
		return

	# Add GXDK hand modifier
	_hand_modifier = GXDKHandModifier3D.new()
	_hand_modifier.keep_bone_length = keep_bone_length
	_hand_modifier.trigger_action = trigger_action
	_hand_modifier.trigger_curl = trigger_curl
	_hand_modifier.grip_action = grip_action
	_hand_modifier.grip_curl = grip_curl
	skeleton_node.add_child(_hand_modifier)

	# Add finger poses modifier
	_finger_pose_modifier = GXDKFingerPosesModifier3D.new()
	_update_finger_poses()
	skeleton_node.add_child(_finger_pose_modifier)

# Find the mesh_instance node child
func _get_mesh_instance_node(p_node : Node) -> MeshInstance3D:
	for child in p_node.get_children():
		if child is MeshInstance3D:
			return child

		var ret : MeshInstance3D = _get_mesh_instance_node(child)
		if ret:
			return ret

	return null


# Set the material on the given hand mesh
func _update_hand_material(p_node : Node, p_material : Material, p_cast_shadows : bool) -> void:
	var mesh_instance = _get_mesh_instance_node(p_node)
	if mesh_instance:
		mesh_instance.material_override = p_material
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if p_cast_shadows \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _update_hand_meshes():
	# Clean up old hand meshes
	_clear_digit_collisions()

	if _hand_modifier:
		_hand_modifier = null

	if _finger_pose_modifier:
		_finger_pose_modifier = null

	if _hand_skeleton:
		_hand_skeleton = null

	if _hand_mesh:
		remove_child(_hand_mesh)
		_hand_mesh.queue_free()
		_hand_mesh = null

	_missing_bones.clear()

	if _ghost_skeleton:
		_ghost_skeleton.skeleton_updated.disconnect(_on_skeleton_updated)
		_ghost_skeleton = null

	if _ghost_mesh:
		remove_child(_ghost_mesh)
		_ghost_mesh.queue_free()
		_ghost_mesh = null

	# Load new ones
	var hand_scene : PackedScene
	if alternative_hand_scene:
		hand_scene = alternative_hand_scene
	elif hand == 0:
		hand_scene = preload("res://addons/gxdk_advance/hands/gltf/LeftHandHumanoid.gltf")
	else:
		hand_scene = preload("res://addons/gxdk_advance/hands/gltf/RightHandHumanoid.gltf")

	if hand_scene:
		_hand_mesh = hand_scene.instantiate()
		if _hand_mesh:
			# GXDK Advance (P36): not while another node draws this hand.
			_hand_mesh.visible = show_hand_mesh and not are_visuals_hidden()
			add_child(_hand_mesh)
			_update_hand_material(_hand_mesh, material_override, true)

			_hand_skeleton = _get_skeleton_node(_hand_mesh)

		_ghost_mesh = hand_scene.instantiate()
		if _ghost_mesh:
			_ghost_mesh.visible = false
			_ghost_mesh.top_level = true
			add_child(_ghost_mesh)
			_add_hand_modifiers(_ghost_mesh)
			_update_hand_material(_ghost_mesh, \
				preload("res://addons/gxdk_advance/hands/gltf/ghost_material.tres"), false)

			# We apply our modifiers to our ghost skeleton,
			# and then copy them to our hand skeleton.
			# Eventually this will allow us to restrict the movement
			# on the hand based on collisions.
			_ghost_skeleton = _get_skeleton_node(_ghost_mesh)
			if _ghost_skeleton:
				_ghost_skeleton.skeleton_updated.connect(_on_skeleton_updated)
				_on_skeleton_updated()

	hand_mesh_changed.emit()
#endregion


#region Private Collision Functions
# Remove all our digit collisions
func _clear_digit_collisions() -> void:
	for digit : String in _digit_collision_shapes:
		var collision_node = _digit_collision_shapes[digit]
		remove_child(collision_node)
		collision_node.queue_free()
	_digit_collision_shapes.clear()
	# GXDK Advance (P44): the bone table points at the shapes just freed.
	_ghost_bones_version = -1
#endregion


#region Signal handling
# React to add/remove/change tracker signal
func _on_tracker_signal(_tracker_name: StringName, _type: int):
	_update_trackers()

# Update our skeleton including creating missing digit collisions
func _on_skeleton_updated() -> void:
	# GXDK Advance (P44): each bone's collision shape comes from a table built when the ghost
	# skeleton changes (_update_ghost_bones), not from matching its name every frame.
	_update_ghost_bones()
	var bone_count = _ghost_skeleton.get_bone_count()
	for i in bone_count:
		var collision_node : CollisionShape3D
		var offset : Transform3D
		offset.origin = Vector3(0.0, 0.015, 0.0) # move to side of object

		if _ghost_bone_palm[i]:
			offset.origin = Vector3(0.0, 0.025, 0.0) # move to side of object
			collision_node = _palm_collision_shape
		else:
			collision_node = _ghost_bone_digits[i]

		if collision_node:
			# TODO it would require a far more complex approach,
			# but being able to check if our collision shapes
			# can move to their new locations would be interesting.

			# For now just copy our transform to our collision shape
			var bone_transform : Transform3D = _ghost_skeleton.get_bone_global_pose(i)
			collision_node.transform = bone_transform * offset

		# And copy our bone transform to our hand skeleton.
		var bone_pose : Transform3D = _ghost_skeleton.get_bone_pose(i)
		_hand_skeleton.set_bone_pose(i, bone_pose)

	skeleton_updated.emit()


# React to player teleported
func _on_player_teleported(from_transform : Transform3D, to_transform : Transform3D):
	var delta_transform: Transform3D = to_transform * from_transform.inverse()

	# Apply our movement directly.
	global_transform = delta_transform * global_transform


# Button was pressed on our controller
func _on_button_pressed(action_name: String):
	# GXDK Advance (P25): already pressed by a virtual input.
	if _is_virtual_pressed(action_name):
		return

	# Just chain this.
	button_pressed.emit(action_name)


# Button was released on our controller
func _on_button_released(action_name: String):
	# GXDK Advance (P25): still pressed by a virtual input.
	if _is_virtual_pressed(action_name):
		return

	# Just chain this.
	button_released.emit(action_name)


# Float input changed on our controller
func _on_input_float_changed(action_name: String, value: float):
	# GXDK Advance (P25): the value combined with a virtual input.
	if _virtual_inputs.has(action_name):
		value = type_convert(get_input(action_name), TYPE_FLOAT)

	# Just chain this.
	input_float_changed.emit(action_name, value)


# Vector2 input changed on our controller
func _on_input_vector2_changed(action_name: String, vector: Vector2):
	# GXDK Advance (P25): the value combined with a virtual input.
	if _virtual_inputs.has(action_name):
		vector = type_convert(get_input(action_name), TYPE_VECTOR2)

	# Just chain this.
	input_vector2_changed.emit(action_name, vector)
#endregion


#region GXDK Advance (P25): virtual inputs
# True if a virtual input presses this button.
func _is_virtual_pressed(action_name: String) -> bool:
	var value : Variant = _virtual_inputs.get(action_name)
	return value is bool and value


# The controller's value combined with a virtual one.
func _combine_input(controller_value : Variant, virtual_value : Variant) -> Variant:
	if controller_value == null:
		return virtual_value

	match typeof(virtual_value):
		TYPE_BOOL:
			return bool(controller_value) or virtual_value
		TYPE_FLOAT, TYPE_INT:
			return maxf(type_convert(controller_value, TYPE_FLOAT), virtual_value)
		TYPE_VECTOR2:
			var c : Vector2 = type_convert(controller_value, TYPE_VECTOR2)
			return virtual_value if virtual_value.length() > c.length() else c

	return virtual_value


# Emits the signal of an input whose combined value changed.
func _emit_input_change(action_name: String, before : Variant, after : Variant) -> void:
	var kind : int = typeof(after if after != null else before)
	match kind:
		TYPE_BOOL:
			var was : bool = type_convert(before, TYPE_BOOL)
			var now : bool = type_convert(after, TYPE_BOOL)
			if now and not was:
				button_pressed.emit(action_name)
			elif was and not now:
				button_released.emit(action_name)
		TYPE_FLOAT, TYPE_INT:
			var now : float = type_convert(after, TYPE_FLOAT)
			if now != type_convert(before, TYPE_FLOAT):
				input_float_changed.emit(action_name, now)
		TYPE_VECTOR2:
			var now : Vector2 = type_convert(after, TYPE_VECTOR2)
			if now != type_convert(before, TYPE_VECTOR2):
				input_vector2_changed.emit(action_name, now)
#endregion


#region GXDK Advance (P36): hand drawn by another node
## Hides this hand's own mesh and ghost hand while [param by] draws the hand in their place (a
## player avatar's arms or body, a piece that covers the hand), and shows them again with
## [param hidden] false once nobody else hides them. It does not change
## [member show_hand_mesh] or [member enable_ghost_hand], so it works in the editor without
## saving anything in the scene and whatever writes those properties meanwhile is kept.
## Collisions, tracking, grabbing and the hand's children do not change. A node that is freed
## stops hiding the hand. GXDK Advance (P36).
func set_visuals_hidden_by(by: Object, hidden: bool) -> void:
	var id : int = by.get_instance_id()
	var at : int = _visual_hiders.find(id)
	if hidden == (at >= 0):
		return

	if hidden:
		_visual_hiders.push_back(id)
	else:
		_visual_hiders.remove_at(at)
	_update_visuals_hidden()


## Returns [code]true[/code] if [param by] hides this hand's mesh and ghost hand, see
## [method set_visuals_hidden_by]. GXDK Advance (P36).
func is_visuals_hidden_by(by: Object) -> bool:
	return _visual_hiders.has(by.get_instance_id())


## Returns [code]true[/code] while some node draws this hand in its place, see
## [method set_visuals_hidden_by]. GXDK Advance (P36).
func are_visuals_hidden() -> bool:
	if _visual_hiders.is_empty():
		return false

	# A node that was freed no longer draws this hand.
	for i in range(_visual_hiders.size() - 1, -1, -1):
		if not is_instance_id_valid(_visual_hiders[i]):
			_visual_hiders.remove_at(i)
			if _visual_hiders.is_empty():
				_update_visuals_hidden()

	return not _visual_hiders.is_empty()


# Applies the state of set_visuals_hidden_by() to the meshes that exist.
func _update_visuals_hidden() -> void:
	var hidden : bool = not _visual_hiders.is_empty()
	if _hand_mesh:
		_hand_mesh.visible = show_hand_mesh and not hidden
	if _ghost_mesh and hidden:
		_ghost_mesh.visible = false
#endregion


#region GXDK Advance (P44): bone tables
# Index of bone_name in _hand_skeleton (-1 if it has none), from a table built again when the
# skeleton or its bones change (Skeleton3D.get_version() counts every added or renamed bone).
func _find_hand_bone(bone_name : String) -> int:
	if _hand_skeleton.get_instance_id() != _hand_bones_skeleton \
			or _hand_skeleton.get_version() != _hand_bones_version:
		_hand_bones_skeleton = _hand_skeleton.get_instance_id()
		_hand_bones_version = _hand_skeleton.get_version()
		_hand_bone_indices.clear()
		for i in _hand_skeleton.get_bone_count():
			var name_i : String = _hand_skeleton.get_bone_name(i)
			# A name used twice keeps its first bone.
			if not _hand_bone_indices.has(name_i):
				_hand_bone_indices[name_i] = i

	return _hand_bone_indices.get(bone_name, -1)


# Builds the collision shape of each bone of _ghost_skeleton when the skeleton, its bones or our
# hand change: the palm shape on the hand's wrist bone, a digit shape (made here the first time)
# on every Proximal, Intermediate and Distal bone, none on the others.
func _update_ghost_bones() -> void:
	if _ghost_skeleton.get_instance_id() == _ghost_bones_skeleton \
			and _ghost_skeleton.get_version() == _ghost_bones_version and hand == _ghost_bones_hand:
		return

	_ghost_bones_skeleton = _ghost_skeleton.get_instance_id()
	_ghost_bones_version = _ghost_skeleton.get_version()
	_ghost_bones_hand = hand

	var bone_count : int = _ghost_skeleton.get_bone_count()
	_ghost_bone_palm.resize(bone_count)
	_ghost_bone_digits.resize(bone_count)
	for i in bone_count:
		var collision_node : CollisionShape3D = null
		var bone_name = _ghost_skeleton.get_bone_name(i)
		_ghost_bone_palm[i] = bone_name == ("LeftHand" if hand == 0 else "RightHand")
		if not _ghost_bone_palm[i] and (bone_name.contains("Proximal") \
				or bone_name.contains("Intermediate") or bone_name.contains("Distal")):
			if _digit_collision_shapes.has(bone_name):
				collision_node = _digit_collision_shapes[bone_name]
			else:
				collision_node = CollisionShape3D.new()
				collision_node.name = bone_name + "Col"
				collision_node.shape = \
					preload("res://addons/gxdk_advance/hands/gxdk_hand_digit.shape")
				collision_node.debug_color = debug_color
				add_child(collision_node, false, Node.INTERNAL_MODE_BACK)
				_digit_collision_shapes[bone_name] = collision_node
		_ghost_bone_digits[i] = collision_node
#endregion
