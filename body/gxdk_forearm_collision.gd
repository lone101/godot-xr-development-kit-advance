#-------------------------------------------------------------------------------
# gxdk_forearm_collision.gd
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

class_name GXDKForearmCollision
extends ShapeCast3D

## GXDK Forearm Collision
##
## Collision of the avatar's forearm ([code]IK_ARMS[/code] or [code]FULL_BODY[/code]) with the
## world.
##
## The GXDK hand only collides with the palm and the fingers: the avatar's forearm, which comes
## from the IK, went through tables and walls. This node is a capsule (its [code]shape[/code])
## that turns on the IK's elbow towards the wrist the controller would set. Every physics step it
## turns it in steps from the last free direction and queries the physics space; it stops at the
## first hit and slides once along the surface. What the wrist is held back
## ([method get_offset]) is added by [GXDKAvatarCollisionHand] to its target, and the avatar's IK
## follows that hand: the visible forearm goes from the elbow to a wrist that has crossed nothing.
##
## It is not a body: it pushes nothing and no [Area3D], ray or projectile sees it. Static bodies
## and frozen rigid bodies of [code]collision_mask[/code] stop it; loose rigid bodies (which the
## hand pushes) and [CharacterBody3D]s do not. It uses [ShapeCast3D] only for its shape, its mask
## and its editor gizmo ([code]enabled[/code] is off). Without the avatar's arms
## ([code]GXDK_HANDS[/code]) it does nothing.


#region Export variables
## Side of the arm: 0 left, 1 right.
@export_enum("Left", "Right") var side := 0
## Hand of this arm ([GXDKAvatarCollisionHand]).
@export var hand_path: NodePath
## [GXDKPlayerAvatar] that gives the avatar's elbow and wrist.
@export var avatar_path: NodePath = ^"../GXDKPlayerAvatar"
## Part of the forearm, from the wrist, that collides (1 = up to the elbow). Leaving the elbow
## out keeps the elbow grazing a wall from pushing the hand away.
@export_range(0.2, 1.0, 0.05) var coverage := 0.85
## Gap between the wrist and the end of the capsule, which is the hand's zone (m).
@export_range(0.0, 0.1, 0.005, "suffix:m") var wrist_margin := 0.02
## Part of the forearm next to the wrist whose hits belong to the hand: it does not brake there
## (the GXDK hand already collides); otherwise a hand inside a wall would drag the arm along it.
@export_range(0.0, 0.5, 0.05) var hand_zone := 0.2
## Wrist travel between two checks when turning (m): less, finer and more expensive.
@export_range(0.005, 0.1, 0.005, "suffix:m") var sweep_step := 0.025
## If the wrist is held back more than this, the forearm stops braking it (m): for teleports or
## an arm lost on the other side of something.
@export_range(0.1, 2.0, 0.01, "suffix:m") var jump_distance := 0.6
## Offset below which the hand does not move (m), so it does not jitter.
@export_range(0.0, 0.02, 0.001, "suffix:m") var dead_zone := 0.003
#endregion


#region Private variables
var _hand: GXDKAvatarCollisionHand
var _avatar: GXDKPlayerAvatar
var _capsule: CapsuleShape3D
var _query := PhysicsShapeQueryParameters3D.new()
# Reused result of the sweep queries (Godot 4.8, no Array or Dictionary per query).
var _shape_hits := _make_shape_hits()
# Reused result of the rest queries while blocked.
var _rest := PhysicsGetRestInfoResult3D.new()
var _space: PhysicsDirectSpaceState3D
var _elbow_origin := Vector3()      # elbow of the last IK in XROrigin3D's space
var _wrist_hand := Vector3()        # wrist of the last IK in the hand's space
var _length := 0.0                  # the avatar's elbow→wrist in the last IK (world m)
var _reach := 0.0                   # elbow→wrist with the hand on the controller, this step (m)
var _center := 0.0                  # from the elbow to the capsule's centre (m)
var _has_arm := false
var _active := false
var _dir_origin := Vector3()        # free elbow→wrist direction, in XROrigin3D's space
var _offset_origin := Vector3()
var _hit_dir := Vector3()           # first direction that hit in the last sweep
#endregion


#region Public functions
## How far the forearm's wrist was held back from where it wanted to go, in the world (zero if
## it does not collide or does not act).
func get_offset() -> Vector3:
	var origin := get_parent() as Node3D
	if not _active or origin == null:
		return Vector3.ZERO
	return origin.global_basis * _offset_origin
#endregion


#region Private functions
func _ready() -> void:
	enabled = false
	if Engine.is_editor_hint():
		return
	top_level = true
	process_physics_priority = -95   # before the GXDK hand (-90), which reads the offset
	_capsule = shape as CapsuleShape3D
	_hand = get_node_or_null(hand_path) as GXDKAvatarCollisionHand
	_avatar = get_node_or_null(avatar_path) as GXDKPlayerAvatar
	if _capsule == null or _hand == null or _avatar == null:
		push_error("GXDKForearmCollision: missing the CapsuleShape3D, the hand or the GXDKPlayerAvatar")
		return
	_hand.forearm = self
	_avatar.forearms_placed.connect(_on_forearms_placed)
	_avatar.mode_changed.connect(func(_m: int) -> void: _has_arm = false)
	_query.shape = _capsule
	_query.collision_mask = collision_mask
	_query.collide_with_areas = false
	_exclude.call_deferred()


# Out of the query: the player itself and every body of the XROrigin3D (the hands).
func _exclude() -> void:
	var rids: Array[RID] = []
	var player := _hand.get_collision_parent()
	if player:
		rids.append(player.get_rid())
	for n in get_parent().get_children():
		if n is CollisionObject3D:
			rids.append((n as CollisionObject3D).get_rid())
	_query.exclude = rids


# false while the hand is gone; a new hand at hand_path (the rig swapped it) is taken.
func _has_hand() -> bool:
	if is_instance_valid(_hand) and _hand.is_inside_tree():
		return true
	_hand = get_node_or_null(hand_path) as GXDKAvatarCollisionHand
	if _hand == null:
		return false
	_hand.forearm = self
	_has_arm = false
	_exclude()
	return true


func _on_forearms_placed() -> void:
	var wrist: Variant = _avatar.get_forearm_frame(side)
	var elbow: Variant = _avatar.get_elbow(side)
	var origin := get_parent() as Node3D
	if wrist == null or elbow == null or origin == null or not _has_hand():
		_has_arm = false
		return
	var m := (wrist as Transform3D).origin
	_elbow_origin = origin.global_transform.affine_inverse() * (elbow as Vector3)
	_wrist_hand = _hand.global_transform.affine_inverse() * m
	_length = (elbow as Vector3).distance_to(m)
	_has_arm = true


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint() or _capsule == null:
		return
	var origin := get_parent() as Node3D
	if not _has_arm or origin == null or _length < 0.05 or not _has_hand():
		_deactivate()
		return
	# Where the forearm would go with the hand on the controller (or on the grab, if there is
	# one), from the elbow of the last IK.
	var hand_t := _hand.global_transform
	if not _hand.has_external_target():
		hand_t = _hand.get_raw_tracked_transform()
	if hand_t == Transform3D():
		_deactivate()
		return
	var o := origin.global_transform
	var elbow := o * _elbow_origin
	var axis := hand_t * _wrist_hand - elbow
	if axis.length_squared() < 1e-6:
		_deactivate()
		return
	# The forearm is checked with the hand where the controller is: if the controller is further
	# than the avatar's forearm, the IK stretches it up to there. The offset turns that wrist
	# around the elbow, so the hand goes right to the tip of the free capsule.
	_reach = axis.length()
	var target := axis / _reach

	# Capsule along the forearm, in the `coverage` stretch closest to the wrist.
	var from := _reach * (1.0 - coverage)
	var to := _reach - wrist_margin
	var height := maxf(to - from, 2.0 * _capsule.radius + 0.001)
	if absf(_capsule.height - height) > 0.005:
		_capsule.height = height
	_center = (from + to) * 0.5
	_space = get_world_3d().direct_space_state

	var dir := target
	if _active:
		dir = _solve(elbow, (o.basis * _dir_origin).normalized(), target)
	var d := (dir - target) * _reach
	if d.length() > jump_distance:
		dir = target
		d = Vector3.ZERO
	_active = true
	_dir_origin = o.basis.inverse() * dir
	var l := d.length()
	d = d * ((l - dead_zone) / l) if l > dead_zone else Vector3.ZERO
	_offset_origin = o.basis.inverse() * d
	global_transform = Transform3D(_basis_with_y(dir), elbow + dir * _center)


# Free direction closest to `target` starting from the previous free one `previous`.
func _solve(elbow: Vector3, previous: Vector3, target: Vector3) -> Vector3:
	# If it was already inside something (the elbow drops a few mm when lowering the hand, or the
	# obstacle moved), it pulls out first; if it can't, it does not brake: getting stuck is worse
	# than going through for a moment.
	if _hits(elbow, previous):
		var out: Variant = _unstick(elbow, previous)
		if out == null:
			return target
		previous = out
	var clear_dir := _sweep(elbow, previous, target)
	if clear_dir.distance_to(target) > 1e-4 and _hit_dir != Vector3.ZERO:
		_query.transform = _pose(elbow, _hit_dir)
		if _space.get_rest_info_into(_query, _rest):
			# A hit next to the wrist: it belongs to the hand, which already collides on its own.
			if (_rest.point - elbow).dot(_hit_dir) > _reach * (1.0 - hand_zone):
				return target
			# A slide: what was left to travel, without the part that goes into the surface.
			var n: Vector3 = _rest.normal
			var missing := (target - clear_dir) * _reach
			var into := missing.dot(n)
			if into < 0.0:
				missing -= n * into
				var other := (clear_dir * _reach + missing).normalized()
				clear_dir = _sweep(elbow, clear_dir, other)
	return clear_dir


# Turns from `from` to `to` in `sweep_step` steps at the wrist; returns the last direction
# without a hit (half refined) and leaves the first one that hits in `_hit_dir`.
func _sweep(elbow: Vector3, from: Vector3, to: Vector3) -> Vector3:
	_hit_dir = Vector3.ZERO
	var angle := from.angle_to(to)
	if angle < 1e-5:
		return to
	var steps := clampi(ceili(angle * _reach / sweep_step), 1, 12)
	var clear_dir := from
	for i in range(1, steps + 1):
		var dir := from.slerp(to, float(i) / steps).normalized()
		if _hits(elbow, dir):
			var bad := dir
			for k in 4:
				var mid := clear_dir.slerp(bad, 0.5).normalized()
				if _hits(elbow, mid):
					bad = mid
				else:
					clear_dir = mid
			_hit_dir = bad
			return clear_dir
		clear_dir = dir
	return to


# Turns the lever on the elbow, moving it along the hit's normal, until it does not collide
# (null if it is still inside after a few attempts).
func _unstick(elbow: Vector3, dir: Vector3) -> Variant:
	for i in 6:
		_query.transform = _pose(elbow, dir)
		if not _space.get_rest_info_into(_query, _rest):
			return dir
		var n: Vector3 = _rest.normal
		# How far to move the tip for the hit point to get 1 cm out (a lever).
		var lever := clampf((_rest.point - elbow).dot(dir) / _reach, 0.2, 1.0)
		dir = (dir * _reach + n * (0.01 / lever)).normalized()
		if not _hits(elbow, dir):
			return dir
	return null


# Any blocking collider is enough, so the count of results does not matter: since Godot 4.8 Jolt
# gives one result per shape against a ConcavePolygonShape3D, not one per triangle.
func _hits(elbow: Vector3, dir: Vector3) -> bool:
	_query.transform = _pose(elbow, dir)
	_space.intersect_shape_into(_query, _shape_hits)
	for i in _shape_hits.get_intersection_count():
		if _blocks(_shape_hits.get_collider(i)):
			return true
	return false


static func _make_shape_hits() -> PhysicsIntersectShapeResult3D:
	var hits := PhysicsIntersectShapeResult3D.new()
	hits.max_intersections = 6
	return hits


# What the forearm does not go through: everything except loose rigid bodies and characters.
static func _blocks(c: Object) -> bool:
	if c is RigidBody3D:
		return (c as RigidBody3D).freeze
	return not (c is CharacterBody3D)


func _pose(elbow: Vector3, dir: Vector3) -> Transform3D:
	return Transform3D(_basis_with_y(dir), elbow + dir * _center)


func _deactivate() -> void:
	_active = false
	_offset_origin = Vector3.ZERO


static func _basis_with_y(y: Vector3) -> Basis:
	var x := y.cross(Vector3.FORWARD)
	if x.length_squared() < 1e-4:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	return Basis(x, y, x.cross(y).normalized())
#endregion
