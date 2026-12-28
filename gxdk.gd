#-------------------------------------------------------------------------------
# gxdk.gd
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
class_name GXDK
extends Node

# GXDK Advance (P43): queries, exclusions and results reused by check_body_collision() (the
# teleport calls it every frame while aiming) and by the exception timer; each result keeps one
# collision, as before.
static var _body_query := PhysicsShapeQueryParameters3D.new()
static var _body_exclude: Array[RID] = []
static var _body_hits := _new_collide_result()
static var _exception_query := PhysicsShapeQueryParameters3D.new()
static var _exception_hits := _new_collide_result()

#region GXDK Node access
## Find the ancestor XRController3D node for a given node.
static func get_xr_controller(p_node : Node3D) -> XRController3D:
	var parent = p_node.get_parent()
	while parent:
		if parent is XRController3D:
			return parent

		parent = parent.get_parent()

	# Not found
	return null


## Find the ancestor XRNode3D node for a given node.
static func get_xr_node(p_node : Node3D) -> XRNode3D:
	var parent = p_node.get_parent()
	while parent:
		if parent is XRNode3D:
			return parent

		parent = parent.get_parent()

	# Not found
	return null


## Find the ancestor XROrigin3D node for a given node.
static func get_xr_origin(p_node : Node3D) -> XROrigin3D:
	var parent = p_node.get_parent()
	while parent:
		if parent is XROrigin3D:
			return parent

		parent = parent.get_parent()

	# Not found
	return null


## Find the ancestor CharacterBody3D node for a given node.
static func get_character_body(p_node : Node3D) -> CharacterBody3D:
	var parent = p_node.get_parent()
	while parent:
		if parent is CharacterBody3D:
			return parent

		parent = parent.get_parent()

	# Not found
	return null


## Find the ancestor CollisionObject3D node for a given node.
static func get_collision_object(p_node : Node3D) -> CollisionObject3D:
	var parent = p_node.get_parent()
	while parent:
		if parent is CollisionObject3D:
			return parent

		parent = parent.get_parent()

	# Not found
	return null
#endregion

#region GXDK Physics helper functions
## Check if this physics body would collide if placed at the given global_transform
static func check_body_collision(physics_body: PhysicsBody3D, at: Transform3D) -> bool:
	var body_rid: RID = physics_body.get_rid()
	var body_state: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(body_rid)
	var space_state: PhysicsDirectSpaceState3D = body_state.get_space_state()
	var query: PhysicsShapeQueryParameters3D = _body_query

	# GXDK Advance (P43): the exclusions are given to the query only when they change.
	if update_body_exclude(physics_body, _body_exclude):
		query.exclude = _body_exclude

	query.collision_mask = physics_body.collision_mask

	for idx in PhysicsServer3D.body_get_shape_count(body_rid):
		var shape_rid: RID = PhysicsServer3D.body_get_shape(body_rid, idx)
		var transform: Transform3D = PhysicsServer3D.body_get_shape_transform(body_rid, idx)

		query.shape_rid = shape_rid
		query.transform = at * transform
		if space_state.collide_shape_into(query, _body_hits):
			return true

	return false


## GXDK Advance (P43): keeps [param exclude] as [param physics_body]'s RID followed by those of
## its collision exceptions (an exception freed before it was removed is skipped) and returns
## true if it had to change it. Give it to a query's [code]exclude[/code] only then: setting
## [code]exclude[/code] rebuilds the physics server's set of RIDs.
static func update_body_exclude(physics_body: PhysicsBody3D, exclude: Array[RID]) -> bool:
	var body_rid: RID = physics_body.get_rid()
	var exceptions: Array[PhysicsBody3D] = physics_body.get_collision_exceptions()
	var changed: bool = exclude.is_empty() or exclude[0] != body_rid
	var count: int = 1
	if not changed:
		for exception in exceptions:
			# Null if the other body was freed before its exception was removed.
			if exception:
				if count >= exclude.size() or exclude[count] != exception.get_rid():
					changed = true
					break
				count += 1
		changed = changed or count != exclude.size()
	if changed:
		exclude.clear()
		exclude.push_back(body_rid)
		for exception in exceptions:
			if exception:
				exclude.push_back(exception.get_rid())
	return changed


static func _new_collide_result() -> PhysicsCollideShapeResult3D:
	var result := PhysicsCollideShapeResult3D.new()
	result.max_collisions = 1
	return result


## Calculate the angle between two vector within the plane of another vector
static func angle_in_plane(p_plane_vector: Vector3, p_a: Vector3, p_b: Vector3) -> float:
	# Take the cross product with our plane vector
	var a: Vector3 = p_plane_vector.cross(p_a).normalized()
	var b: Vector3 = p_plane_vector.cross(p_b).normalized()

	# Now calculate the angle
	var angle = acos(a.dot(b))

	# Check alignment with plane vector
	var cross: Vector3 = a.cross(b).normalized()
	if cross.dot(p_plane_vector) < 0.0:
		angle = -angle

	return angle


## Calculate the axis-angle rotation between two orientations.
static func rotation_to_axis_angle(start_orientation : Basis, end_orientation : Basis) -> Vector3:
	var delta_basis : Basis = end_orientation * start_orientation.inverse()
	var delta_quad : Quaternion = delta_basis.get_rotation_quaternion()
	var delta_axis : Vector3 = delta_quad.get_axis().normalized()
	var delta_angle : float = delta_quad.get_angle()

	return delta_axis * delta_angle


## Calculate and apply force needed to move rigid body to target.
static func apply_force_to_target(
		delta: float,
		apply_to: PhysicsBody3D,
		global_target_position: Vector3,
		proportion: float = 1.0,
		parent_linear_velocity: Vector3 = Vector3(),
		parent_angular_velocity: Vector3 = Vector3(),
		parent_global_position: Vector3 = Vector3()
	):
	if not apply_to is RigidBody3D and not apply_to is PhysicalBone3D:
		push_error("apply_force_to_target only works with RigidBody3D and PhysicalBone3D")
		return

	# GXDK Advance (P64): with no time passing (Engine.time_scale 0) no force gets it there.
	if delta <= 0.0:
		return

	# Apply force to move hand to tracked location:
	# acceleration = (distance - current_velocity * t) / (0.5 * t²)
	var half_t2 = 0.5 * delta * delta

	# Grab our rigid body state.
	var state : PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(apply_to.get_rid())

	# GXDK Advance (P63): a body out of the physics space has no state, nothing to push.
	if not state:
		return

	# Calculate the distance we need to travel
	var distance: Vector3 = global_target_position - apply_to.global_position

	# Add in required movement based on parent movement
	distance += parent_linear_velocity * delta

	# And add in required movement based on parent rotation.
	var angle : float = parent_angular_velocity.length()
	if angle > 0.0:
		var q : Quaternion = Quaternion(parent_angular_velocity / angle, angle * delta)
		var was_position = apply_to.global_position - parent_global_position
		var new_position = q * was_position
		distance += (new_position - was_position)

	# Now calculate our velocity
	var current_velocity = state.linear_velocity * clamp(1.0 - (state.total_linear_damp * delta), 0.0, 1.0)

	# Add our gravity.
	current_velocity += state.total_gravity * delta

	# And calculate the required force and apply it
	var needed_acceleration : Vector3 = (distance - (current_velocity * delta)) / half_t2
	var linear_force : Vector3 = (0.5 / state.inverse_mass) * needed_acceleration # No idea why * 0.5???

	# Apply proportional
	linear_force = proportion * linear_force

	if apply_to is RigidBody3D:
		apply_to.apply_central_force(linear_force)
	elif apply_to is PhysicalBone3D:
		apply_to.apply_central_impulse(linear_force * delta)


## Calculate and apply torque needed to orientate rigid body to target.
## Works with RigidBody3D and PhysicalBone3D.
static func apply_torque_to_target(
		delta : float,
		apply_to: PhysicsBody3D,
		global_target_orientation : Basis,
		proportion : float = 1.0,
		parent_angular_velocity : Vector3 = Vector3(),
		parent_global_orientation : Basis = Basis()
	):
	if not apply_to is RigidBody3D and not apply_to is PhysicalBone3D:
		push_error("apply_torque_to_target only works with RigidBody3D and PhysicalBone3D")
		return

	# GXDK Advance (P64): with no time passing (Engine.time_scale 0) no torque gets it there.
	if delta <= 0.0:
		return

	# Apply torque to rotate hand to tracked orientation:
	var half_t2 = 0.5 * delta * delta

	# Grab our rigid body state.
	var state : PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(apply_to.get_rid())

	# GXDK Advance (P63): a body out of the physics space has no state, nothing to turn.
	if not state:
		return

	var inertia_tensor: Basis = state.inverse_inertia_tensor.inverse()

	var delta_axis_angle : Vector3 = GXDK.rotation_to_axis_angle(apply_to.global_basis, global_target_orientation)
	var velocity : Vector3 = -apply_to.angular_velocity
	if parent_angular_velocity.length() > 0.0:
		# Localise and add our parents angular velocity
		velocity += parent_global_orientation * parent_angular_velocity

	# Q: Shouldn't we subtract the current velocity?!?
	var needed_angular_acceleration : Vector3 = (delta_axis_angle + (velocity * delta)) / half_t2
	var torque : Vector3 = inertia_tensor * needed_angular_acceleration * 0.5 # Why 0.5?

	# Apply as our torque
	if apply_to is RigidBody3D:
		apply_to.apply_torque(proportion * torque)
	elif apply_to is PhysicalBone3D:
		# PhysicalBone3D has no torque functions, apply the impulse for this step instead.
		PhysicsServer3D.body_apply_torque_impulse(apply_to.get_rid(), proportion * torque * delta)
#endregion

#region GXDK Collision exception handler
# Helper functions to track collision exceptions.
# Note: We should only ever have a few collision exceptions in play
# at any given time, so looping an array is fine.

const DEFAULT_DELAY = 1.0

class CollisionExceptionPair:
	var bodyA: PhysicsBody3D
	var bodyB: PhysicsBody3D
	var count: int
	var inferred: bool
	var delay: float
	var registered: bool
	var rid_a: RID
	var rid_b: RID

static var _collision_exception_pairs: Array[CollisionExceptionPair]
static var _collision_check_timer: Timer
static var _collision_check_wait_time: float = 0.1


## Set how often we check collisions for our released collision exceptions.
static func set_collision_check_update_rate(times_per_second: float):
	if times_per_second <= 0.0:
		return

	_collision_check_wait_time = 1.0 / times_per_second
	if _collision_check_timer:
		_collision_check_timer.wait_time = _collision_check_wait_time


# Check our collision exception array for a physics body pair
static func _find_collision_exception_pair(bodyA: PhysicsBody3D, bodyB: PhysicsBody3D, add_if_missing: bool = true) -> CollisionExceptionPair:
	for cep in _collision_exception_pairs:
		if cep.bodyA == bodyA and cep.bodyB == bodyB:
			return cep

		if cep.bodyA == bodyB and cep.bodyB == bodyA:
			return cep

	if add_if_missing:
		var cep: CollisionExceptionPair = CollisionExceptionPair.new()
		cep.bodyA = bodyA
		cep.bodyB = bodyB
		cep.count = 0
		cep.inferred = false
		cep.delay = DEFAULT_DELAY
		cep.registered = false
		cep.rid_a = bodyA.get_rid()
		cep.rid_b = bodyB.get_rid()
		_collision_exception_pairs.push_back(cep)
		_watch_body(bodyA)
		_watch_body(bodyB)
		return cep
	else:
		return null


# Our timer function to check if we can remove collision exceptions.
static func _on_collision_check_timer():
	# We loop a copy so we can modify the original
	var pairs: Array[CollisionExceptionPair] = _collision_exception_pairs.duplicate()

	for cep in pairs:
		if not is_instance_valid(cep.bodyA) or not is_instance_valid(cep.bodyB):
			# No longer valid, probably because our scene was unloaded.
			# Remove the exception from the body that is still alive and erase.
			_remove_freed_collision_exception(cep)
			_collision_exception_pairs.erase(cep)
		elif cep.count == 0 and not cep.inferred:
			if cep.delay > 0.0:
				cep.delay = max(0.0, cep.delay - _collision_check_wait_time)
				continue

			# Check if bodyA and bodyB are no longer colliding and if so,
			# remove collisions and free.
			var is_colliding: bool = false
			var body_state: PhysicsDirectBodyState3D = PhysicsServer3D.body_get_direct_state(cep.bodyA.get_rid())

			# GXDK Advance (P63): out of the physics space, it touches nothing.
			if not body_state:
				cep.bodyA.remove_collision_exception_with(cep.bodyB)
				cep.bodyB.remove_collision_exception_with(cep.bodyA)
				_collision_exception_pairs.erase(cep)
				continue

			var space_state: PhysicsDirectSpaceState3D = body_state.get_space_state()
			var query: PhysicsShapeQueryParameters3D = _exception_query

			# Temporarily set a unique layer for bodyB,
			# so we're only checking collisions with bodyB.
			# We user layer 32 assuming nobody uses that :)
			var was_bodyB_layer = cep.bodyB.collision_layer
			cep.bodyB.collision_layer = 1 << 31

			# Setup our query 
			query.collision_mask = 1 << 31

			# Check for collisions
			for owner_id in cep.bodyA.get_shape_owners():
				query.transform = cep.bodyA.global_transform * cep.bodyA.shape_owner_get_transform(owner_id)

				for shape_id in cep.bodyA.shape_owner_get_shape_count(owner_id):
					var shape: Shape3D = cep.bodyA.shape_owner_get_shape(owner_id, shape_id)
					# GXDK Advance (P43): by RID, so the reused query keeps no shape alive.
					query.shape_rid = shape.get_rid()

					if space_state.collide_shape_into(query, _exception_hits):
						is_colliding = true
						break

				if is_colliding:
					break

			# Reset our bodyB layer to what it was.
			cep.bodyB.collision_layer = was_bodyB_layer

			# If we are no longer colliding, time to free.
			if not is_colliding:
				cep.bodyA.remove_collision_exception_with(cep.bodyB)
				cep.bodyB.remove_collision_exception_with(cep.bodyA)
				_collision_exception_pairs.erase(cep)

	# If we have nothing left to check, don't need to keep our timer running.
	if _collision_check_timer and _collision_exception_pairs.is_empty():
		_collision_check_timer.stop()

## Add a collision exception between these two physics bodies.
## If a collision exception was already created, we refcount this.
static func add_collision_exception(bodyA: PhysicsBody3D, bodyB: PhysicsBody3D):
	var cep: CollisionExceptionPair = _find_collision_exception_pair(bodyA, bodyB)

	# If new entry we add our collision exceptions
	if not cep.registered:
		bodyA.add_collision_exception_with(bodyB)
		bodyB.add_collision_exception_with(bodyA)
		cep.registered = true

	cep.count = cep.count + 1

	_update_inferred_collision_exceptions()

	# First time? Create our collision timer on our root.
	if not _collision_check_timer:
		var scene_tree: SceneTree = bodyA.get_tree()
		var root: Node = scene_tree.get_root()

		_collision_check_timer = Timer.new()
		_collision_check_timer.name = "CollisionCheckTimer"
		_collision_check_timer.wait_time = _collision_check_wait_time
		root.add_child(_collision_check_timer)

		_collision_check_timer.timeout.connect(_on_collision_check_timer)

	# And start our timer.
	if _collision_check_timer and _collision_check_timer.is_stopped():
		_collision_check_timer.start()


## Remove a collision exception between these two physics bodies.
## The collision exception is only removed if we've called this for
## each time [add_collision_exception] was called AND the two
## bodies no longer collide.
static func remove_collision_exception(bodyA: PhysicsBody3D, bodyB: PhysicsBody3D):
	var cep: CollisionExceptionPair = _find_collision_exception_pair(bodyA, bodyB, false)
	if not cep:
		return

	if cep.count == 0:
		push_warning("Called remove_collision_exception without matching add_collision_exception")
		return

	cep.count = cep.count - 1

	_update_inferred_collision_exceptions()

	if cep.count == 0:
		# Reset our delay just in case.
		cep.delay = DEFAULT_DELAY

		# Note: Once this hits 0, it will be freed in our timer when
		# we no longer collide.


# Connect to a body so we can remove its collision exceptions when it is freed.
static func _watch_body(body: PhysicsBody3D) -> void:
	var callable: Callable = _on_watched_body_tree_exiting.bind(body)
	if not body.tree_exiting.is_connected(callable):
		body.tree_exiting.connect(callable)


# A body with collision exceptions leaves the tree. If it is being freed,
# the physics server would keep its RID in the exception list of the other body,
# and get_collision_exceptions() would return null for it (and log an error).
static func _on_watched_body_tree_exiting(body: PhysicsBody3D) -> void:
	if body.is_queued_for_deletion():
		var removed: bool = false
		for cep in _collision_exception_pairs.duplicate():
			if cep.bodyA == body or cep.bodyB == body:
				if cep.registered and is_instance_valid(cep.bodyA) and is_instance_valid(cep.bodyB):
					cep.bodyA.remove_collision_exception_with(cep.bodyB)
					cep.bodyB.remove_collision_exception_with(cep.bodyA)
				_collision_exception_pairs.erase(cep)
				removed = true

		if removed:
			_update_inferred_collision_exceptions()
	else:
		# Freed directly or just removed from the tree, check once it is gone.
		_remove_freed_collision_exceptions.call_deferred()


# Remove the collision exceptions of pairs in which a body was freed.
static func _remove_freed_collision_exceptions() -> void:
	for cep in _collision_exception_pairs.duplicate():
		if not is_instance_valid(cep.bodyA) or not is_instance_valid(cep.bodyB):
			_remove_freed_collision_exception(cep)
			_collision_exception_pairs.erase(cep)


# Remove the exception from the body of this pair that is still alive, by RID.
static func _remove_freed_collision_exception(cep: CollisionExceptionPair) -> void:
	if not cep.registered:
		return

	if is_instance_valid(cep.bodyA):
		PhysicsServer3D.body_remove_collision_exception(cep.rid_a, cep.rid_b)
	if is_instance_valid(cep.bodyB):
		PhysicsServer3D.body_remove_collision_exception(cep.rid_b, cep.rid_a)


# Make sure we have additional collisions for chained objects.
static func _update_inferred_collision_exceptions():
	var pairs: Array[CollisionExceptionPair]

	# Reset our inferred state
	for cep in _collision_exception_pairs:
		cep.inferred = false
		if cep.count > 0:
			pairs.push_back(cep)

	for cep in pairs:
		var new_pairs: Array[CollisionExceptionPair]
		new_pairs.append_array(_infer_collision_exceptions(cep.bodyA, cep.bodyB, pairs))
		new_pairs.append_array(_infer_collision_exceptions(cep.bodyB, cep.bodyA, pairs))
		pairs.append_array(new_pairs)


# Infer collision exceptions between two objects, by checking collision exceptions for bodyA
static func _infer_collision_exceptions(bodyA: PhysicsBody3D, bodyB: PhysicsBody3D, pairs: Array[CollisionExceptionPair]) -> Array[CollisionExceptionPair]:
	var new_pairs: Array[CollisionExceptionPair]
	for cep in pairs:
		if cep.bodyA == bodyA and cep.bodyB != bodyB:
			var inferred_cep: CollisionExceptionPair = _find_collision_exception_pair(bodyB, cep.bodyB)

			# If new entry we add our collision exceptions
			if not inferred_cep.registered:
				inferred_cep.bodyA.add_collision_exception_with(inferred_cep.bodyB)
				inferred_cep.bodyB.add_collision_exception_with(inferred_cep.bodyA)
				inferred_cep.registered = true

			inferred_cep.inferred = true

			if not pairs.has(inferred_cep):
				new_pairs.push_back(inferred_cep)

	return new_pairs
#endregion

#region Deprecated functions
## Apply a linear force to a RigidBody based on a target location
## @deprecated old PID based physics code
static func apply_linear_force(
		delta : float,
		apply_to: RigidBody3D,
		global_target_position : Vector3,
		proportional_gain : float,
		derivative_gain : float,
		target_offset : Vector3 = Vector3(),
		parent_linear_velocity : Vector3 = Vector3(),
		parent_angular_velocity : Vector3 = Vector3(),
		parent_global_position : Vector3 = Vector3()
	):
	# GXDK Advance (P64): a delta of 0 would divide by zero.
	if delta <= 0.0:
		return

	var target_global_offset = apply_to.global_basis * target_offset
	var original_position = apply_to.global_position + target_global_offset
	var delta_movement = global_target_position - original_position
	var velocity = -apply_to.linear_velocity

	# Add parent linear velocity
	velocity += parent_linear_velocity

	# And hand velocity resulting from rotation.
	# TODO: If stepped rotation is used, we overpower the system, possibly skip!
	var angle : float = parent_angular_velocity.length()
	if angle > 0.0:
		var q : Quaternion = Quaternion(parent_angular_velocity / angle, angle * delta)
		var was_position = original_position - parent_global_position
		var new_position = q * was_position
		velocity += (new_position - was_position) / delta

	if delta_movement.length() > 0.0 or velocity.length() > 0.0:
		# Calculate proportional term
		var p : Vector3 = delta_movement * proportional_gain

		# Calculate derivative term
		var d : Vector3 = velocity * derivative_gain

		var force = p + d

		# Apply mass!
		# force *= apply_to.mass

		# TODO: Restrict maximum force!

		# Apply force logic.
		# apply_to.apply_central_force(force)
		apply_to.apply_force(force, target_global_offset)


## Apply a torque force to a RigidBody based on a target orientation
## @deprecated old PID based physics code
static func apply_torque(
		delta : float,
		apply_to: RigidBody3D,
		global_target_orientation : Basis,
		proportional_gain : float,
		derivative_gain : float,
		target_offset : Basis = Basis(),
		parent_angular_velocity : Vector3 = Vector3(),
		parent_global_orientation : Basis = Basis()
	):
	var adjusted_target_orientation : Basis = global_target_orientation * target_offset.inverse()
	var delta_axis_angle : Vector3 = GXDK.rotation_to_axis_angle(apply_to.global_basis, adjusted_target_orientation)
	var velocity : Vector3 = -apply_to.angular_velocity
	if parent_angular_velocity.length() > 0.0:
		# Localise and add our parents angular velocity
		velocity += apply_to.global_basis.inverse() * parent_global_orientation * parent_angular_velocity

	if delta_axis_angle.length() > 0.0 or velocity.length() > 0.0:
		# Calculate proportional term
		var p : Vector3 = delta_axis_angle * proportional_gain

		# Calculate derivative term
		var d : Vector3 = velocity * derivative_gain

		# Add together to get our input
		var pd = p + d

		# TODO: possibly apply inertia? Especially if we apply forces to held object

		# TODO: restrict maximum torque

		# Apply as our torque
		apply_to.apply_torque(pd)
#endregion
