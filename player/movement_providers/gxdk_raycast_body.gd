#-------------------------------------------------------------------------------
# gxdk_raycast_body.gd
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
class_name GXDKRaycastBody
extends GXDKMovementProvider

## GXDKRaycastBody is a movement provider that handles the player body collision
## in combination with a raycast to controll the players correct distance
## from the ground.
##
## Note: This node will add a collision shape to your character body!

#region Export variables
@export_group("Player body")

## Height of person head.
## Our eye level is assumed to be halfway.
@export_range(0.1, 1.0, 0.01) var head_height = 0.25:
	set(value):
		head_height = value
		if is_inside_tree():
			if _capsule_shape:
				_capsule_shape.height = head_height + torso_height

			if _debug_mesh:
				_debug_mesh.height = head_height + torso_height

## Height of our torso.
@export_range(0.1, 1.0, 0.01) var torso_height = 0.8:
	set(value):
		torso_height = value
		if is_inside_tree():
			if _capsule_shape:
				_capsule_shape.height = head_height + torso_height

			if _debug_mesh:
				_debug_mesh.height = head_height + torso_height

			if Engine.is_editor_hint():
				if _collision_shape:
					_collision_shape.position.y = _default_eye_level - torso_height * 0.5

## Radius of our torso
@export_range(0.1, 1.0, 0.01) var torso_radius = 0.3:
	set(value):
		torso_radius = value
		if is_inside_tree():
			if _capsule_shape:
				_capsule_shape.radius = torso_radius

			if _debug_mesh:
				_debug_mesh.radius = torso_radius

@export_group("Physics")

## How much deeper do we check?
@export var raycast_over_extent : float = 0.1

## PID controller that manages our height from ground.
@export var pid_controller : GXDKLinearPIDController = \
	preload("res://addons/gxdk_advance/player/movement_providers/default_raycast_pid_controller.tres")

## GXDK Advance (P53): while the floor holds the body, cancel the gravity the
## [GXDKLocomotionHandler] adds, so the PID only corrects the height error and the
## body rests on the floor. Off, the PID holds gravity with a height error and the
## body rests below the floor (0.19 m at 60 Hz, 0.16 m at 72 Hz), as before.
@export var compensate_gravity : bool = true

@export_group("Debug")

## Show our debug shape.
## (Godot doesn't show internal collision shapes by default)
@export var show_debug_shape : bool = true:
	set(value):
		show_debug_shape = value
		if _debug_mesh_instance:
			_debug_mesh_instance.visible = show_debug_shape

## Show some debug information in headset
@export var debug_show_info : bool = false

#endregion

#region Private variables
# GXDK Advance (P53): how far above the floor it still holds the body (m), and the speed up from
# which a body in that band is left alone (m/s).
const REST_BAND : float = 0.02
const RISING_SPEED : float = 0.5

# Default eye level we use, should be nice to source this from GXDKPhysicalMovementHandler
# but this is for editor purposes only...
var _default_eye_level : float = 1.6

# Our collision and capsule objects.
var _collision_shape : CollisionShape3D
var _capsule_shape : CapsuleShape3D

# Debug objects to visualise our capsule
var _debug_mesh_instance : MeshInstance3D
var _debug_mesh : CapsuleMesh
var _debug_info : Label3D

# Are we currently on the floor?
var _is_on_floor : bool = true

# Get the fiction value for our current floor
var _floor_friction : float = 1.0

# GXDK Advance (P43): the floor ray's query, exclusions and result, reused every frame.
var _floor_query := PhysicsRayQueryParameters3D.new()
var _floor_exclude : Array[RID] = []
var _floor_hit := PhysicsIntersectRayResult3D.new()
#endregion

#region Public functions
## Are we currently on the floor according to our logic here?
func is_on_floor() -> bool:
	return _is_on_floor


## Get the friction factor of the surface we're standing on
func get_floor_friction() -> float:
	return _floor_friction
#endregion

#region Private functions
# The body support keeps working while another provider has control (GXDK Advance).
func _init() -> void:
	pauses_for_others = false


# GXDK Advance (P53): the default PID is a preloaded resource, shared by every raycast body, and
# it stores the integral and the last error: each body gets its own copy.
func _ready() -> void:
	if not Engine.is_editor_hint() and pid_controller and not pid_controller.resource_local_to_scene:
		pid_controller = pid_controller.duplicate()


# Verifies if we have a valid configuration.
func _get_configuration_warnings() -> PackedStringArray:
	var warnings := super._get_configuration_warnings()

	if not pid_controller:
		warnings.push_back("You need to setup a PID controller for height control.")

	# Return warnings
	return warnings


# Node was added to our scene tree
func _enter_tree():
	super._enter_tree()

	if _character_body:
		_capsule_shape = CapsuleShape3D.new()
		_capsule_shape.radius = torso_radius
		_capsule_shape.height = head_height + torso_height

		_collision_shape = CollisionShape3D.new()
		_collision_shape.shape = _capsule_shape
		_collision_shape.position.y = _default_eye_level - torso_height * 0.5
		_character_body.add_child.call_deferred(_collision_shape, false, Node.INTERNAL_MODE_BACK)

		if Engine.is_editor_hint():
			var debug_material : ShaderMaterial = ShaderMaterial.new()
			debug_material.shader = load("res://addons/gxdk_advance/shaders/unshaded_with_alpha.gdshader")
			debug_material.set_shader_parameter("albedo", Color("#00b6b71b"))
			
			_debug_mesh = CapsuleMesh.new()
			_debug_mesh.radius = torso_radius
			_debug_mesh.height = head_height + torso_height
			_debug_mesh.material = debug_material

			_debug_mesh_instance = MeshInstance3D.new()
			_debug_mesh_instance.mesh = _debug_mesh
			_debug_mesh_instance.visible = show_debug_shape
			_collision_shape.add_child(_debug_mesh_instance, false, Node.INTERNAL_MODE_BACK)

	if _locomotion_handler:
		_locomotion_handler.register_on_floor_callback(is_on_floor)
		_locomotion_handler.register_floor_friction_callback(get_floor_friction)


# Node was removed from our scene tree
func _exit_tree():
	if _collision_shape:
		_collision_shape.queue_free()
		_collision_shape = null

	# capsule and debug mesh will automatically be freed
	_capsule_shape = null
	_debug_mesh_instance = null
	_debug_mesh = null

	if _locomotion_handler:
		_locomotion_handler.unregister_on_floor_callback.call_deferred(is_on_floor)
		_locomotion_handler.unregister_floor_friction_callback(get_floor_friction)

	super._exit_tree()

## Called by our locomotion handler.
func _process_locomotion(delta : float) -> void:
	# If not enabled, ignore it.
	if not enabled or not _character_body or not _locomotion_handler:
		return

	var character_transform_inverse = _character_body.global_transform.inverse()

	# First get our eye level.
	var eye_level : float = _default_eye_level
	if _collision_shape:
		# Get our previous eye level just in case we lost tracking
		eye_level = _collision_shape.position.y + torso_height * 0.5

	var head_tracker : XRPositionalTracker = XRServer.get_tracker("head")
	if head_tracker:
		var head_pose : XRPose = head_tracker.get_pose("default")
		if head_pose and head_pose.has_tracking_data:
			var head_position = XRServer.world_origin * head_pose.get_adjusted_transform().origin
			eye_level = (character_transform_inverse * head_position).y

	# TODO: Need to react to eye_level being smaller than (torso_height + eye_level * 0.5),
	# we should react by "laying down" but for now we just cap it
	eye_level = max(eye_level, torso_height + eye_level * 0.5)

	# Position our collision.
	if _collision_shape:
		_collision_shape.position.y = eye_level - torso_height * 0.5

	# We need a PID controller, or this next bit will not work.
	if not pid_controller:
		return

	# Perform a raycast to find out how far above the ground we are.
	var rid = _character_body.get_rid()
	var space = PhysicsServer3D.body_get_space(rid)
	var state : PhysicsDirectSpaceState3D = PhysicsServer3D.space_get_direct_state(space)
	if not state:
		return

	# GXDK Advance (P43): the body and its exceptions are given to the query only when they change.
	var query : PhysicsRayQueryParameters3D = _floor_query
	if GXDK.update_body_exclude(_character_body, _floor_exclude):
		query.exclude = _floor_exclude
	query.collision_mask = _character_body.collision_mask
	query.from = _character_body.global_transform * Vector3(0.0, eye_level - torso_height - head_height * 0.5, 0.0)
	query.to = _character_body.global_transform * Vector3(0.0, -raycast_over_extent, 0.0)
	var collision : PhysicsIntersectRayResult3D = _floor_hit
	var collision_height : float = -99.0
	if not state.intersect_ray_into(query, collision):
		_is_on_floor = false
	else:
		# Note: in this setup our move_and_slide won't understand whether we are on the floor or not.
		# We thus need to mimic the behaviour normally handled by CharacterBody3D

		# Untyped on purpose: the collider can be a CSGShape3D (use_collision),
		# which is not a CollisionObject3D.
		var collision_object = collision.collider
		collision_height = (character_transform_inverse * collision.position).y
		var collision_normal : Vector3 = character_transform_inverse.basis * collision.normal
		# GXDK Advance (P53): with compensate_gravity the body rests on the floor itself, so the
		# floor also holds it a little above (REST_BAND, or what gravity drops it in one step
		# when that is more, with a long step): there the PID pulls it down gently instead of
		# letting it fall and bounce, unless it moves up fast (a jump, a climb).
		var body_up : Vector3 = _character_body.global_basis.y.normalized()
		var band : float = 0.0
		if compensate_gravity:
			var fall : float = absf(_character_body.get_gravity().dot(body_up)) * delta * delta
			band = maxf(REST_BAND, fall)
		var rising : bool = collision_height < 0.0 \
			and _character_body.velocity.dot(body_up) > RISING_SPEED
		if collision_height < -band:
			_is_on_floor = false
		else:
			# GXDK Advance (P27): the normal is in the body's space: compare it with its local up.
			var collision_angle = collision_normal.angle_to(Vector3.UP)
			if _character_body.floor_stop_on_slope and collision_angle <= _character_body.wall_min_slide_angle:
				# We're on the floor, but don't slide
				_is_on_floor = true
			else:
				# We're only on floor if our collision angle is smaller than our max floor angle
				_is_on_floor = (collision_angle <= _character_body.floor_max_angle)

				# Also make gravity push us away from the floor
				# GXDK Advance (P27): without the part along gravity, not along world Y,
				# and off the global normal (gravity is global too).
				var gravity : Vector3 = _character_body.get_gravity()
				if gravity.length_squared() > 0.0:
					var push : Vector3 = gravity.bounce(collision.normal) * delta
					_character_body.velocity += push.slide(-gravity.normalized())

			if not rising:
				# GXDK Advance (P53): the floor holds the body up against gravity (the handler adds
				# it after us), so the PID only corrects the error instead of holding gravity with
				# it.
				# The floor also stops a body that sinks into it, instead of a spring that bounces
				# it and winds the PID's integral up.
				if compensate_gravity:
					var gravity_up : float = _character_body.get_gravity().dot(body_up)
					if gravity_up < 0.0:
						_character_body.velocity -= body_up * gravity_up * delta
					var sinking : float = _character_body.velocity.dot(body_up)
					if collision_height > 0.0 and sinking < 0.0:
						_character_body.velocity -= body_up * sinking

				# Use a PID controller to control our height.
				var pid_factor : float = pid_controller.calculate(delta, collision_height, 0.0)
				_character_body.velocity -= _character_body.global_basis.y * pid_factor

		_floor_friction = 0.0
		if _is_on_floor:
			# TODO: If what we are standing on is a moving platform,
			# we should apply that movement to our character.

			var physics_material : PhysicsMaterial = null
			if collision_object is StaticBody3D:
				physics_material = collision_object.physics_material_override
			elif collision_object is RigidBody3D:
				physics_material = collision_object.physics_material_override

			if physics_material:
				# Get our floor friction
				_floor_friction = physics_material.friction
			else:
				_floor_friction = 1.0

	if debug_show_info:
		if not _debug_info:
			_debug_info = Label3D.new()
			_debug_info.pixel_size = 0.002
			add_child.call_deferred(_debug_info, false, Node.INTERNAL_MODE_BACK)

		_debug_info.position = Vector3(0.0, eye_level, -0.75)

		_debug_info.text = "Eye level: %0.2fm
Current level: %0.2fm
" % [ eye_level, eye_level - collision_height ]
		_debug_info.visible = true
	elif _debug_info:
		_debug_info.visible = false
#endregion
