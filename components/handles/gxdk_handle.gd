#-------------------------------------------------------------------------------
# gxdk_handle.gd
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
class_name GXDKHandle
extends StaticBody3D

## Handle, knob or pull that [GXDKPickup] grabs and that moves a [GXDKHandleJoint].
##
## It is a small body with its [CollisionShape3D] on the handle, inside the piece it moves (a
## door's leaf, a drawer's front, a lever's arm). When grabbed, the hand stays on the handle and
## follows the piece while it moves; the closest [GXDKHandleJoint] among its ancestors (or
## [member joint]) follows the controller within its limits. Without a joint it is a fixed
## handhold that only reports with its signals.[br][br]
## [b]It does not make the player climb or throw them[/b], except with
## [member climb_when_locked]. GXDK grabs [StaticBody3D]s and frozen bodies as static handholds:
## it moves the player instead of the object. This body solves the grab itself
## ([code]_xr_custom_pickup_handler[/code] returns true), so GXDK does not apply that logic,
## neither at a limit nor, by default, with the piece locked ([member GXDKHandleJoint.locked]).
## With [member climb_when_locked] and the piece locked (or no joint), it returns false and GXDK
## turns the handle into a handhold to climb (a locked door, an articulated rung); it needs patch
## P15 of [GXDKPickup].[br][br]
## [b]Where the hand goes.[/b] If the handle has a [GXDKGrabPoint] child, it rules (with its
## finger poses), as on any GXDK object, and the hand goes onto the point even if it was held back
## from the controller when grabbing (by a wall or the piece itself). If not, and
## [member palm_normal] is not zero, the palm is placed on the handle: facing it, at
## [member palm_clearance] from its centre and, if it is a bar, with the knuckles along
## [member bar_axis]. With the avatar's hand from
## [code]body/[/code] ([GXDKAvatarCollisionHand]) it uses its
## [method GXDKAvatarCollisionHand.attach_palm_to], which knows the model's palm; with the GXDK
## hand, the same computation GXDK does when grabbing by the surface. With both at zero, the hand
## stays where GXDK puts it.[br][br]
## It goes on layer 19 ([constant DEFAULT_LAYER]) and collides with nothing: outside layers 1-8,
## which the player's body collides with, or it would trip over the handle when crossing a
## doorway. Add layer 19 to the hands' [member GXDKPickup.collision_mask].[br][br]
## [b]Lever and press.[/b] With [member turn_node], that piece (the lever or the knob) turns
## [member turn_degrees] when the handle is grabbed and turns back on release. With
## [member press_action], the controller action (for example [code]"trigger"[/code]) toggles the
## piece between open and closed with the hand next to the handle, within [member press_radius]
## and without grabbing it; the lever turns and comes back.

## Emitted when the handle is grabbed.
signal grabbed(pickup: GXDKPickup)
## Emitted when the handle is released (also when it lets go by moving away, see
## [member release_distance]).
signal released(pickup: GXDKPickup)
## Emitted when [member press_action] is pressed with the hand next to the handle; [param opening]
## says where the piece goes (true, towards [member GXDKHandleJoint.max_value]).
signal pressed(pickup: GXDKPickup, opening: bool)

## Default physics layer of handles (19, [constant GXDKPhysicsLayers.HANDLE]).
const DEFAULT_LAYER := GXDKPhysicsLayers.HANDLE
## Thresholds of an analog action: it counts as pressed above [constant PRESS_ON] and as released
## below [constant PRESS_OFF] (hysteresis).
const PRESS_ON := 0.8
const PRESS_OFF := 0.6

#region Export variables
## Joint the handle moves. Empty = the closest [GXDKHandleJoint] among the ancestors.
@export var joint: GXDKHandleJoint:
	set(new_value):
		joint = new_value
		update_configuration_warnings()

## Where the handle comes out of its surface, in this body's space (the palm faces the other way).
## Zero = the hand stays where GXDK puts it.
@export var palm_normal: Vector3 = Vector3.ZERO

## Axis of the bar in this body's space: the knuckles (from index to little) run along it. Zero on
## a knob: the turn the hand came with is kept.
@export var bar_axis: Vector3 = Vector3.ZERO

## Distance (m) from the handle's centre to the palm's centre, along [member palm_normal].
@export_range(0.0, 0.2, 0.001, "or_greater") var palm_clearance: float = 0.03

## If the controller gets further than this (m) from where the hand is on the handle (the piece
## reached its limit or is locked and the player keeps pulling), it lets go. 0 = never.
@export_range(0.0, 2.0, 0.01, "or_greater") var release_distance: float = 0.35

## With the piece locked ([member GXDKHandleJoint.locked]) or no joint, the handle is a static
## handhold: GXDK moves the player when pulling (climbing), like with a [StaticBody3D].
## Off (default), it never moves the player.
@export var climb_when_locked: bool = false

@export_group("Lever turn")
## Piece that turns when the handle is grabbed: the lever or the knob (it need not be this body).
## It turns about its own origin. Empty = nothing turns.
@export var turn_node: Node3D:
	set(new_value):
		if turn_node and _has_turn_rest:
			turn_node.transform = _turn_rest
		turn_node = new_value
		_has_turn_rest = false

## Turn axis in the space of [member turn_node].
@export var turn_axis: Vector3 = Vector3.FORWARD

## Degrees [member turn_node] turns when the handle is grabbed (the sign gives the direction).
## 0 = no turn.
@export_range(-180.0, 180.0, 0.5, "suffix:°") var turn_degrees: float = 0.0

## Seconds it takes to turn when grabbed and to turn back when released.
@export_range(0.0, 2.0, 0.01, "suffix:s") var turn_time: float = 0.15
@export_range(0.0, 2.0, 0.01, "suffix:s") var turn_return_time: float = 0.25

@export_group("Press")
## Controller action that, with the hand next to the handle and not holding it, toggles the piece
## between open ([member GXDKHandleJoint.max_value]) and closed
## ([member GXDKHandleJoint.min_value]). Analog (with hysteresis) or a button. Empty = it can't be
## pressed.
@export var press_action: String = "":
	set(new_value):
		press_action = new_value
		if is_inside_tree():
			set_physics_process(not press_action.is_empty() and not Engine.is_editor_hint())

## Distance (m) from the hand to the handle's centre to be able to press.
@export_range(0.01, 0.5, 0.005, "or_greater", "suffix:m") var press_radius: float = 0.08

## Seconds the piece takes to open or close when pressed.
@export_range(0.0, 5.0, 0.01, "suffix:s") var press_time: float = 0.5
@export_group("")
#endregion


#region Private variables
var _pickups: Array[GXDKPickup] = []
var _turn_rest: Transform3D
var _has_turn_rest: bool = false
var _turn: float = 0.0
var _turn_tween: Tween
# Per pickup: true if its press action is held (it does not count again until released).
var _press_state: Dictionary = {}
#endregion


#region Public functions
## The player's body the hand of [param pickup] belongs to (the [CollisionObject3D] parent of its
## [GXDKCollisionHand] or its [XRController3D]); null if there is none.
static func get_player_body(pickup: GXDKPickup) -> PhysicsBody3D:
	var hand := pickup.get_xr_collision_hand()
	var body: CollisionObject3D
	if hand:
		body = hand.get_collision_parent()
	else:
		var controller := GXDK.get_xr_controller(pickup)
		if controller:
			body = GXDK.get_collision_object(controller)
	return body as PhysicsBody3D


## Toggles the piece between open and closed, like pressing [member press_action]. Returns true if
## the piece moves (it does not when locked, held or without a joint).
func toggle(pickup: GXDKPickup = null) -> bool:
	var j := get_joint()
	if not j or j.locked or j.is_held():
		return false
	var opening := j.get_ratio() < 0.5
	j.move_to(j.max_value if opening else j.min_value, press_time)
	_turn_to(1.0, turn_time, true)
	pressed.emit(pickup, opening)
	return true


## true if the handle makes the player climb right now: [member climb_when_locked] and the piece
## locked or without a joint.
func is_climbable() -> bool:
	if not climb_when_locked:
		return false
	var j := get_joint()
	return j == null or j.locked


## Joint the handle moves ([member joint] or the closest ancestor); null if there is none.
func get_joint() -> GXDKHandleJoint:
	if joint:
		return joint
	var node := get_parent()
	while node:
		if node is GXDKHandleJoint:
			return node
		node = node.get_parent()
	return null


## true if a hand holds the handle.
func is_held() -> bool:
	return not _pickups.is_empty()


## Global pose of the hand on the handle for [param pickup], as GXDK computes it when grabbing by
## the surface but at the handle's centre and with [member palm_normal] and [member bar_axis]. It
## is the pose of the [GXDKPickup] node, not the hand's. [code]Transform3D()[/code] if
## [member palm_normal] is zero.
func get_pickup_pose_on_handle(pickup: GXDKPickup) -> Transform3D:
	var g := global_transform.orthonormalized()
	var n := (g.basis * palm_normal).normalized()
	if n == Vector3.ZERO:
		return Transform3D()
	var is_left := false
	var hand := pickup.get_xr_collision_hand()
	if hand:
		is_left = hand.hand == 0
	else:
		var controller := GXDK.get_xr_controller(pickup)
		is_left = controller and \
			controller.get_tracker_hand() == XRPositionalTracker.TRACKER_HAND_LEFT
	# Same axes as GXDKPickup when grabbing by the surface: X out of the palm on the right hand
	# (the other way on the left) and Z along the knuckles' line.
	var x := -n if is_left else n
	var current := pickup.global_basis
	var z := (g.basis * bar_axis).normalized()
	z -= x * z.dot(x)
	if z.length_squared() < 1e-6:
		z = x.cross(current.y)
		if z.length_squared() < 1e-6:
			z = x.cross(current.z)
	z = z.normalized()
	if z.dot(current.z) < 0.0:
		z = -z
	var t := Transform3D(Basis(x, z.cross(x), z), g.origin + n * palm_clearance)
	return t * Transform3D(Basis(), -pickup.detection_offset)
#endregion


#region GXDKPickup hooks
## Called by [GXDKPickup] when the handle is grabbed.
func picked_up(pickup: GXDKPickup) -> void:
	if pickup in _pickups:
		return
	_pickups.append(pickup)
	_fit_hand(pickup)
	_turn_to(1.0, turn_time)
	var j := get_joint()
	if j and not is_climbable():
		j.begin_drag(self, pickup)
	grabbed.emit(pickup)


## Called by [GXDKPickup] every physics frame while it holds the handle. Returns true: the handle
## solves the grab and GXDK does not move the player (no climbing) or push anything. With
## [method is_climbable], it returns false and GXDK treats it as a static handhold.
func _xr_custom_pickup_handler(pickup: GXDKPickup, _delta: float,
		controller_target: Transform3D, _global_target: Transform3D) -> bool:
	var j := get_joint()
	if is_climbable():
		# Static handhold: let GXDK move the player (patch P15). The piece is not dragged, so the
		# player collides with it again.
		if j:
			j.end_drag(pickup)
		return false
	if release_distance > 0.0:
		var hand := pickup.get_xr_collision_hand()
		var held_at := hand.global_position if hand else global_position
		if held_at.distance_to(controller_target.origin) > release_distance:
			pickup.drop_held_object()
			return true
	if j:
		# In case it was unlocked with the hand on the handle: start dragging from where it is.
		j.begin_drag(self, pickup)
		j.drag(pickup, controller_target)
	return true


## Called by [GXDKPickup] when the handle is released. GXDK removes the hand's pose by itself,
## which is set on this body.
func dropped(pickup: GXDKPickup) -> void:
	if pickup not in _pickups:
		return
	_pickups.erase(pickup)
	var j := get_joint()
	if j:
		j.end_drag(pickup)
	if _pickups.is_empty():
		_turn_to(0.0, turn_return_time)
	released.emit(pickup)
#endregion


#region Private functions
func _init() -> void:
	collision_layer = DEFAULT_LAYER
	collision_mask = 0


func _ready() -> void:
	set_physics_process(not press_action.is_empty() and not Engine.is_editor_hint())


# Press with the hand next to the handle (see [member press_action]).
func _physics_process(_delta: float) -> void:
	if press_action.is_empty():
		return
	for pickup: GXDKPickup in GXDKPickup._pickup_handlers:
		if not is_instance_valid(pickup):
			continue
		var hand := pickup.get_xr_collision_hand()
		var near := hand != null and pickup.get_picked_up() == null \
			and hand.global_position.distance_to(global_position) <= press_radius
		if not near:
			_press_state.erase(pickup)
			continue
		var value := _input_value(hand.get_input(press_action))
		if not _press_state.has(pickup):
			# If the hand arrives already pressing, it does not count until it releases.
			_press_state[pickup] = value > PRESS_OFF
			continue
		if not _press_state[pickup] and value > PRESS_ON:
			_press_state[pickup] = true
			toggle(pickup)
		elif _press_state[pickup] and value < PRESS_OFF:
			_press_state[pickup] = false


static func _input_value(v: Variant) -> float:
	if v is float:
		return v
	if v is bool:
		return 1.0 if v else 0.0
	return 0.0


# Turns [member turn_node] to [param t] (0 rest, 1 turned) in [param duration] seconds; with
# [param and_back], it comes back afterwards.
func _turn_to(t: float, duration: float, and_back: bool = false) -> void:
	if not turn_node or is_zero_approx(turn_degrees) or turn_axis.is_zero_approx():
		return
	if not _has_turn_rest:
		_turn_rest = turn_node.transform
		_has_turn_rest = true
	if _turn_tween and _turn_tween.is_valid():
		_turn_tween.kill()
	if not is_inside_tree():
		_set_turn(t)
		return
	_turn_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_turn_tween.tween_method(_set_turn, _turn, t, maxf(duration, 0.001))
	if and_back:
		_turn_tween.tween_method(_set_turn, t, 0.0, maxf(turn_return_time, 0.001))


func _set_turn(t: float) -> void:
	_turn = t
	if turn_node and _has_turn_rest:
		turn_node.transform = _turn_rest \
			* Transform3D(Basis(turn_axis.normalized(), deg_to_rad(turn_degrees) * t), Vector3.ZERO)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if find_children("*", "CollisionShape3D", false, false).is_empty() \
			and find_children("*", "CollisionPolygon3D", false, false).is_empty():
		warnings.append("Add a CollisionShape3D so GXDKPickup can find this handle.")
	if not get_joint() and not climb_when_locked:
		warnings.append("No GXDKHandleJoint ancestor: this handle won't move anything.")
	return warnings


func _exit_tree() -> void:
	_press_state.clear()
	for pickup in _pickups.duplicate():
		if is_instance_valid(pickup) and pickup.get_picked_up() == self:
			pickup.drop_held_object()
		else:
			dropped(pickup)


# Places the hand on the handle (see the class description). GXDK already set its pose on this
# body; adding another one on the same body replaces it, and GXDK removes it on release.
func _fit_hand(pickup: GXDKPickup) -> void:
	var hand := pickup.get_xr_collision_hand()
	if not hand:
		return
	# The pickup's position in the hand is used and not its global pose: GXDK has already moved
	# the hand to its own grab.
	var pickup_in_hand := hand.global_transform.affine_inverse() * pickup.global_transform
	var point := pickup.get_picked_up_grab_point()
	if point:
		# GXDK already puts the pickup on the point (patch P66; before, plus the gap the hand had
		# from the controller when grabbing, so it could stay in the air). It goes on the point
		# again from where it is now; the point's finger poses are kept (patch P8).
		var on_point := global_transform.affine_inverse() \
			* point.get_hand_transform(pickup.global_position) * pickup_in_hand.affine_inverse()
		hand.add_target_override(self, 1, on_point)
		return
	if palm_normal.is_zero_approx():
		return
	var g := global_transform.orthonormalized()
	if hand.has_method("attach_palm_to"):
		hand.call("attach_palm_to", self, g.origin, g.basis * palm_normal, g.basis * bar_axis,
			palm_clearance)
		return
	var pose := get_pickup_pose_on_handle(pickup)
	if pose == Transform3D():
		return
	# The hand, where it leaves the pickup in the pose.
	var offset := global_transform.affine_inverse() * pose * pickup_in_hand.affine_inverse()
	hand.add_target_override(self, 1, offset)
#endregion
