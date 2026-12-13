#-------------------------------------------------------------------------------
# gxdk_full_body_modifier3d.gd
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

class_name GXDKFullBodyModifier3D
extends SkeletonModifier3D

## GXDK Full Body Modifier
##
## Full body of any humanoid in first person.
##
## It goes as a child of the avatar's [Skeleton3D], before [GXDKArmsModifier3D] (created by
## [GXDKPlayerAvatar], which puts the model's root on the floor under the head with the torso's
## yaw). Every frame, in skeleton space:[br]
## 1. Head at the camera's pose (the eyes at [member eye_offset]), hips under the head (they go
##    down if the player crouches) and spine and neck bent to reach it, with part of the head's
##    turn spread along the torso.[br]
## 2. Legs with [GXDKTwoBoneIK] towards feet planted on the floor (a ray downwards). A foot steps
##    when the body moves away from it or turns too much, and never both at once. The hips go
##    down as much as the planted feet need to stay within [member leg_reach] of the legs'
##    length, the knees straighten softly near full extension ([member leg_softness]) and each
##    knee points over its foot. Without a floor underneath (flying, falling) the legs hang at
##    rest.[br]
## 3. Seated ([member seated], decided by [GXDKPlayerAvatar]): hips on the seat with the torso
##    towards the head, thighs forwards and feet on the floor in front of the knees.[br]
## The head is not touched: [GXDKPlayerAvatar] hides it by splitting its mesh
## ([GXDKHeadMeshSplitter], KIT-13), not by scaling the bone.


#region Export variables
## Eyes relative to the head bone at rest, in metres and in the avatar's frame
## (x = left, y = up, z = forwards).
@export var eye_offset := Vector3(0.0, 0.08, 0.09)
## How much of the head's lean the spine absorbs instead of moving the hips (0..1).
@export_range(0.0, 1.0, 0.05) var tilt_share := 0.6
## Part of the head's turn relative to the torso spread along the spine.
@export_range(0.0, 1.0, 0.05) var spine_twist := 0.4

@export_group("Legs")
## Layers of the floor the feet are planted on.
@export_flags_3d_physics var floor_mask := 1
## Distance (m) between the foot and its ideal place from which it steps.
@export var step_threshold := 0.22
## Body turn relative to the foot from which it steps.
@export_range(0.0, 90.0, 1.0, "radians_as_degrees") var foot_turn_threshold := deg_to_rad(35.0)
## Duration of a step (s).
@export var step_duration := 0.22
## Height the foot is lifted in a step (m).
@export var step_height := 0.07
## Distance between the feet when standing (m), whatever the model's at rest.
@export var stance_width := 0.22
## Where the knee points in the avatar's frame (x = out, y = up, z = forwards), turned with
## its foot.
@export var knee_direction := Vector3(0.12, 0.0, 1.0)
## Most of the leg's length a planted foot may be from its hip (0.9..1): the hips go down for it,
## up to [member max_hip_drop]. With straight legs a foot a little away from under the hip does
## not reach the floor and drags with the body.
@export_range(0.9, 1.0, 0.005) var leg_reach := 0.97
## How far the hips may go down for the planted feet to reach (m).
@export var max_hip_drop := 0.06
## How fast the hips go down or up for the feet (m/s).
@export var hip_drop_speed := 0.6
## How far ahead of the moving body a step lands, in seconds of its velocity: walking, the feet
## keep up with it instead of trailing behind.
@export var step_lead := 0.3
## Fraction of the leg's length short of full extension from which the knee straightens softly
## ([method GXDKTwoBoneIK.solve]); 0 = it snaps straight.
@export_range(0.0, 0.2, 0.01) var leg_softness := 0.04

@export_group("Seated")
## Seat height above the floor (m). 0 = deduce it from the head: the hips go under the eyes with
## the torso upright (the highest since sitting down, so leaning does not lower them).
@export var seat_height := 0.0
## How far the hips can slide on the seat for the head to reach the camera (m).
@export var seat_slide := 0.12
## Knee spacing when seated (m).
@export var seated_knee_width := 0.24
## How far the foot is in front of the knee when seated (m).
@export var seated_foot_forward := 0.06
#endregion


#region Public variables
## XR camera (assigned by [GXDKPlayerAvatar]).
var camera: Node3D
## Bodies the floor ray ignores (the player and its hands).
var exclude: Array[RID] = []
## Seated: hips on the seat and legs bent in front (set by [GXDKPlayerAvatar]). When it changes
## the seat is measured again and the feet are planted again.
var seated := false:
	set(value):
		if value != seated:
			_seat_level = -INF
			for f: Foot in _feet:
				f.planted = false
		seated = value
#endregion


#region Private variables
var _ready_to_pose := false
var _bones := {}
var _up := Vector3.UP
var _forward := Vector3.BACK
var _left := Vector3.RIGHT
var _meter := 1.0                # metres -> skeleton units
var _spine: Array[int] = []      # from the hips (excluded) to the head (excluded)
var _legs := [false, false]
var _leg_length: Array[Vector2] = [Vector2(), Vector2()]
var _feet: Array[Foot] = [Foot.new(), Foot.new()]
# Bones resolved in configure() (per side for the legs) and the rests read every frame: hips and
# head (global), hip joints and feet (global, per side) and the spine's rotations (local).
var _hips := -1
var _head := -1
var _upper_leg := PackedInt32Array([-1, -1])
var _lower_leg := PackedInt32Array([-1, -1])
var _foot := PackedInt32Array([-1, -1])
var _hips_rest := Transform3D()
var _head_rest := Transform3D()
var _upper_leg_rest: Array[Vector3] = [Vector3(), Vector3()]
var _foot_rest: Array[Transform3D] = [Transform3D(), Transform3D()]
var _spine_rest: Array[Quaternion] = []
var _posed := false             # false until the first pose: dt 0, no easing
var _drop := 0.0                 # hips lowered for the feet (skeleton units), eased
var _velocity := Vector3()       # hips' velocity over the floor (world m/s), eased
# Floor ray, the exclude it was last given and its reused result (Godot 4.8, no Dictionary).
var _floor_ray := PhysicsRayQueryParameters3D.new()
var _floor_ray_exclude: Array[RID] = []
var _ray_hit := PhysicsIntersectRayResult3D.new()
var _last_hips := Vector3.INF    # hips in the world last frame
var _knee_height := 0.0          # knees at rest above the floor (skeleton units)
var _seat_level := -INF          # seated hips above the floor (skeleton units)
#endregion


# Where a foot is and its step in progress (world space).
class Foot:
	var planted := false
	var pos := Vector3()
	var yaw := 0.0
	var t := 1.0                 # step progress (1 = not stepping)
	var wait := 0.0              # time with the foot somewhat out of place
	var from := Vector3()
	var to := Vector3()
	var from_yaw := 0.0


#region Public functions
## [param bones]: role -> index ([method GXDKBoneProfile.resolve]). [param forward] and
## [param up]: the avatar's, in skeleton space. [param meter]: one metre in skeleton units.
func configure(skel: Skeleton3D, bones: Dictionary, forward: Vector3, up: Vector3,
		meter: float) -> void:
	_bones = bones
	_up = up.normalized()
	_forward = forward.normalized()
	_left = _up.cross(_forward).normalized()
	_meter = meter
	if not _bones.has("hips") or not _bones.has("head"):
		push_warning("GXDKFullBodyModifier3D: the skeleton has no hips or head")
		return
	_spine.clear()
	_spine_rest.clear()
	for p in ["spine", "chest", "upper_chest", "neck"]:
		if _bones.has(p):
			_spine.append(_bones[p])
			_spine_rest.append(skel.get_bone_rest(_bones[p]).basis.get_rotation_quaternion())
	_hips = _bones["hips"]
	_head = _bones["head"]
	_hips_rest = skel.get_bone_global_rest(_hips)
	_head_rest = skel.get_bone_global_rest(_head)
	for s in 2:
		var suffix := "_l" if s == 0 else "_r"
		_legs[s] = _bones.has("upper_leg" + suffix) and _bones.has("lower_leg" + suffix) \
			and _bones.has("foot" + suffix)
		if _legs[s]:
			_upper_leg[s] = _bones["upper_leg" + suffix]
			_lower_leg[s] = _bones["lower_leg" + suffix]
			_foot[s] = _bones["foot" + suffix]
			_leg_length[s] = GXDKTwoBoneIK.lengths(skel, _upper_leg[s], _lower_leg[s], _foot[s])
			_upper_leg_rest[s] = skel.get_bone_global_rest(_upper_leg[s]).origin
			_foot_rest[s] = skel.get_bone_global_rest(_foot[s])
		_feet[s] = Foot.new()
	var knees: Array[float] = []
	for suffix in ["_l", "_r"]:
		if _bones.has("lower_leg" + suffix):
			knees.append(_up.dot(skel.get_bone_global_rest(_bones["lower_leg" + suffix]).origin))
	_knee_height = (knees[0] + knees[-1]) * 0.5 if not knees.is_empty() \
		else 0.5 * _up.dot(skel.get_bone_global_rest(_bones["hips"]).origin)
	_ready_to_pose = true


## The avatar's eye height at rest above the root, in skeleton units.
func rest_eye_height(skel: Skeleton3D) -> float:
	if not _bones.has("head"):
		return 0.0
	var head := skel.get_bone_global_rest(_bones["head"]).origin
	var floor_level := 0.0
	for s in 2:
		var suffix := "_l" if s == 0 else "_r"
		if _bones.has("foot" + suffix):
			floor_level = minf(floor_level,
				_up.dot(skel.get_bone_global_rest(_bones["foot" + suffix]).origin))
	return _up.dot(head) + eye_offset.y * _meter - floor_level
#endregion


#region Private functions
# Smooths with the engine's delta (it follows Engine.time_scale), not the wall clock.
func _process_modification_with_delta(delta: float) -> void:
	var skel := get_skeleton()
	if not _ready_to_pose or not skel or not camera or not camera.is_inside_tree():
		return
	var dt := clampf(delta, 0.0, 0.1) if _posed else 0.0
	_posed = true

	var inv := skel.global_transform.affine_inverse()
	var cam := inv * camera.global_transform
	var cam_b := cam.basis.orthonormalized()
	# Turn that takes the avatar at rest (facing _forward) to face like the camera (-Z).
	var turn := Basis(Quaternion(_forward, -cam_b.z)) if _forward.dot(-cam_b.z) > -0.999 \
		else Basis(_up, PI)
	turn = _align_up(turn, cam_b.y)
	var eye_frame := eye_offset.x * _left + eye_offset.y * _up + eye_offset.z * _forward
	var head_target := cam.origin - turn * (eye_frame * _meter)

	# 1. Torso: two passes so the head ends where the camera is.
	var hips_rest := _hips_rest
	var d_rest := _head_rest.origin - hips_rest.origin
	var hips := head_target - d_rest
	var vertical := _up * _up.dot(hips - hips_rest.origin)
	var horizontal := (hips - hips_rest.origin) - vertical
	hips = hips_rest.origin + horizontal * (1.0 - tilt_share) \
		+ _up * minf(_up.dot(vertical), 0.02 * _meter)
	var relative_yaw := _yaw_around(turn, _up)
	if seated:
		hips = _seated_hips(skel, hips_rest, d_rest, head_target, relative_yaw)
	else:
		var drop := _hip_drop(skel, hips, hips_rest)
		_drop = move_toward(_drop, drop, hip_drop_speed * _meter * dt) if dt > 0.0 else drop
		hips -= _up * _drop
		for _pass in 2:
			var head_now := _pose_torso(skel, hips, hips_rest.basis, head_target, relative_yaw)
			var error := head_target - head_now
			# Only corrected horizontally and downwards: with straight legs, it goes no higher.
			var ev := _up * minf(_up.dot(error), 0.0)
			hips += error - _up * _up.dot(error) + ev
	var head_pos := _pose_torso(skel, hips, hips_rest.basis, head_target, relative_yaw)
	var head_b := turn * _head_rest.basis.orthonormalized()
	skel.set_bone_global_pose(_head, Transform3D(head_b, head_pos))

	# 2. Legs.
	for s in 2:
		if not _legs[s]:
			continue
		if seated:
			_pose_seated_leg(skel, s)
		else:
			_pose_leg(skel, s, hips, dt)
	_track_velocity(skel.global_transform * hips, dt)


## Seated hips: on the seat, under the head with the torso upright, and sliding up to
## [member seat_slide] for the head to reach the camera. They only go up (half standing), never
## below the seat.
func _seated_hips(skel: Skeleton3D, hips_rest: Transform3D, d_rest: Vector3,
		head_target: Vector3, relative_yaw: float) -> Vector3:
	if seat_height > 0.0:
		_seat_level = seat_height / maxf(skel.global_transform.basis.get_scale().x, 1e-6)
	else:
		_seat_level = maxf(_seat_level, _up.dot(head_target - d_rest))
	var level := clampf(_seat_level, _knee_height * 0.7, _knee_height * 1.6)
	var seat := hips_rest.origin + _up * (level - _up.dot(hips_rest.origin))
	var hips := seat
	for _pass in 2:
		var head_now := _pose_torso(skel, hips, hips_rest.basis, head_target, relative_yaw)
		var error := head_target - head_now
		hips += error - _up * _up.dot(error) + _up * maxf(_up.dot(error), 0.0)
		var off := hips - seat
		var rise := maxf(_up.dot(off), 0.0)
		var slide := (off - _up * _up.dot(off)).limit_length(seat_slide * _meter)
		hips = seat + slide + _up * rise
	return hips


## Seated leg: thigh forwards from the hip and foot on the floor in front of the knee.
func _pose_seated_leg(skel: Skeleton3D, s: int) -> void:
	var upper_leg := _upper_leg[s]
	var foot := _foot[s]
	var foot_rest := _foot_rest[s]
	var outward := _left * (1.0 if s == 0 else -1.0)
	var root := skel.get_bone_global_pose(upper_leg).origin
	var hips := skel.get_bone_global_pose(_hips).origin
	# Knee in front of the hip, at hip height and with the knees apart.
	var knee := root + _forward * _leg_length[s].x
	knee += outward * (0.5 * seated_knee_width * _meter - _left.dot(knee - hips) \
		* (1.0 if s == 0 else -1.0))
	var ankle_height := _up.dot(foot_rest.origin)
	var target := knee + _forward * seated_foot_forward * _meter
	target += _up * (ankle_height - _up.dot(target))
	# The real floor, if there is one within half a metre of the model's sole.
	var g_skel := skel.global_transform
	var up_g := (g_skel.basis * _up).normalized()
	var sc := g_skel.basis.get_scale().x
	var from_g := g_skel * (target + _up * (_up.dot(knee) - _up.dot(target)))
	if _ray(skel, from_g, g_skel * target - up_g * 0.5):
		target = g_skel.affine_inverse() * (_ray_hit.position + up_g * ankle_height * sc)
	_feet[s].planted = false
	var pole := _forward + _up * 0.2 + outward * knee_direction.x
	GXDKTwoBoneIK.solve(skel, upper_leg, _lower_leg[s], foot, _leg_length[s], target, pole, false)
	_orient_foot(skel, foot, foot_rest, 0.0)


## Places hips and spine; returns where the head bone ends up.
func _pose_torso(skel: Skeleton3D, hips: Vector3, hips_b: Basis, head_target: Vector3,
		relative_yaw: float) -> Vector3:
	skel.set_bone_global_pose(_hips, Transform3D(hips_b, hips))
	for k in _spine.size():
		skel.set_bone_pose_rotation(_spine[k], _spine_rest[k])
	var head_now := skel.get_bone_global_pose(_head).origin
	var from := (head_now - hips).normalized()
	var to := (head_target - hips).normalized()
	var total := Quaternion(from, to) * Quaternion(_up, relative_yaw * spine_twist) \
		if from.dot(to) > -0.999 else Quaternion()
	if not _spine.is_empty():
		var part := Quaternion().slerp(total, 1.0 / _spine.size())
		for i in _spine:
			var g := skel.get_bone_global_pose(i)
			skel.set_bone_global_pose(i, Transform3D(Basis(part) * g.basis, g.origin))
	return skel.get_bone_global_pose(_head).origin


func _pose_leg(skel: Skeleton3D, s: int, hips: Vector3, dt: float) -> void:
	var upper_leg := _upper_leg[s]
	var foot := _foot[s]
	var foot_rest := _foot_rest[s]
	var hips_rest := _hips_rest.origin
	var length := _leg_length[s].x + _leg_length[s].y
	# Ideal place of the foot: under the hip, `stance_width` from the other one and as far
	# forward as at rest.
	var rel := foot_rest.origin - hips_rest
	var side := _left * (0.5 * stance_width * _meter * (1.0 if s == 0 else -1.0))
	var ideal := hips + side + _forward * _forward.dot(rel) \
		+ _up * (_up.dot(foot_rest.origin) - _up.dot(hips))
	var g_skel := skel.global_transform
	var up_g := (g_skel.basis * _up).normalized()
	var sc := g_skel.basis.get_scale().x   # skeleton units -> world metres
	var ankle_height := _up.dot(foot_rest.origin) * sc
	var from_g := g_skel * (ideal + _up * (_up.dot(hips) - _up.dot(ideal)))
	var to_g := from_g - up_g * (length * sc + ankle_height + 0.35)
	var hit := _ray(skel, from_g, to_g)
	var state := _feet[s]
	var yaw_g := _global_yaw(g_skel)
	var pole := _left * (1.0 if s == 0 else -1.0) * knee_direction.x \
		+ _up * knee_direction.y + _forward * knee_direction.z
	if not hit:
		# Without a floor: the leg hangs at rest relative to the hip.
		state.planted = false
		var hanging := hips + side + _up * _up.dot(rel) + _forward * 0.05 * _meter
		GXDKTwoBoneIK.solve(skel, upper_leg, _lower_leg[s], foot, _leg_length[s], hanging, pole,
			false)
		_orient_foot(skel, foot, foot_rest, 0.0)
		return
	var target_g: Vector3 = _ray_hit.position + up_g * ankle_height
	if not state.planted:
		state.planted = true
		state.pos = target_g
		state.yaw = yaw_g
		state.t = 1.0
	var other := _feet[1 - s]
	if state.t >= 1.0 and (other.t >= 1.0 or not other.planted):
		# Still with the foot somewhat out of place: after a moment, a step to put it back.
		var lead := _velocity.slide(up_g) * step_lead
		var mismatch := (target_g + lead * 0.5 - state.pos).slide(up_g).length()
		state.wait = state.wait + dt if mismatch > step_threshold * 0.25 else 0.0
		var far := mismatch > step_threshold or state.wait > 0.6
		var turned := absf(angle_difference(state.yaw, yaw_g)) > foot_turn_threshold
		if far or turned:
			state.from = state.pos
			state.from_yaw = state.yaw
			# A bit beyond the ideal place, in the step's direction.
			state.to = target_g + lead + (target_g - state.pos).slide(up_g) * 0.3 \
				* clampf(1.0 - lead.length() / maxf(step_threshold, 0.01), 0.0, 1.0)
			state.t = 0.0
			state.wait = 0.0
	if state.t < 1.0:
		state.t = minf(state.t + dt / maxf(step_duration, 0.01), 1.0)
		var t := state.t
		state.pos = state.from.lerp(state.to, t) + up_g * sin(PI * t) * step_height
		# Turned along the step, at the pace the foot travels.
		state.yaw = lerp_angle(state.from_yaw, yaw_g, smoothstep(0.0, 1.0, t))
	var target := g_skel.affine_inverse() * state.pos
	var foot_yaw := angle_difference(yaw_g, state.yaw)
	# The knee points over its foot, which turns later than the body.
	GXDKTwoBoneIK.solve(skel, upper_leg, _lower_leg[s], foot, _leg_length[s], target,
		Basis(_up, foot_yaw) * pole, false, INF, 1.0, 1.0, leg_softness)
	_orient_foot(skel, foot, foot_rest, foot_yaw)


## How far (skeleton units) the hips at [param hips] go down so each planted foot is within
## [member leg_reach] of its leg's length from its hip, up to [member max_hip_drop].
func _hip_drop(skel: Skeleton3D, hips: Vector3, hips_rest: Transform3D) -> float:
	var drop := 0.0
	var to_skel := skel.global_transform.affine_inverse()
	for s in 2:
		var state := _feet[s]
		if not _legs[s] or not state.planted:
			continue
		var joint := hips + _upper_leg_rest[s] - hips_rest.origin
		var v := to_skel * state.pos - joint
		var reach := (_leg_length[s].x + _leg_length[s].y) * leg_reach
		# A foot further than the reach across still asks for the most drop (no jump when it gets
		# there).
		var across := minf((v - _up * _up.dot(v)).length(), reach)
		var down := -_up.dot(v)
		drop = maxf(drop, down - sqrt(reach * reach - across * across))
	return clampf(drop, 0.0, max_hip_drop * _meter)


## Eases the hips' velocity over the floor (for [member step_lead]); a jump of more than half a
## metre (a teleport) starts again from rest.
func _track_velocity(hips_g: Vector3, dt: float) -> void:
	if dt <= 0.0 or _last_hips == Vector3.INF or hips_g.distance_to(_last_hips) > 0.5:
		_velocity = Vector3()
	else:
		_velocity = _velocity.lerp((hips_g - _last_hips) / dt, 1.0 - exp(-8.0 * dt))
	_last_hips = hips_g


func _orient_foot(skel: Skeleton3D, foot: int, foot_rest: Transform3D, yaw: float) -> void:
	var g := skel.get_bone_global_pose(foot)
	skel.set_bone_global_pose(foot,
		Transform3D(Basis(_up, yaw) * foot_rest.basis.orthonormalized(), g.origin))


# Floor ray from `from` to `to`: true if it hits, with the hit in _ray_hit.
func _ray(skel: Skeleton3D, from: Vector3, to: Vector3) -> bool:
	var world := skel.get_world_3d()
	if not world:
		return false
	_floor_ray.from = from
	_floor_ray.to = to
	_floor_ray.collision_mask = floor_mask
	# exclude is given to the query only when it changes (setting it rebuilds the server's set).
	if exclude != _floor_ray_exclude:
		_floor_ray_exclude = exclude.duplicate()
		_floor_ray.exclude = exclude
	return world.direct_space_state.intersect_ray_into(_floor_ray, _ray_hit)


func _global_yaw(g_skel: Transform3D) -> float:
	var f := g_skel.basis * _forward
	return atan2(f.x, f.z)


## Angle of basis [param b] around [param axis] (its yaw component).
func _yaw_around(b: Basis, axis: Vector3) -> float:
	var f := b * _forward
	f = f - axis * axis.dot(f)
	if f.length_squared() < 1e-6:
		return 0.0
	return _forward.signed_angle_to(f.normalized(), axis)


## Completes the turn so the avatar's "up" matches the camera's (roll).
func _align_up(turn: Basis, camera_up: Vector3) -> Basis:
	var f := (turn * _forward).normalized()
	var current_up := turn * _up
	var wanted_up := camera_up - f * f.dot(camera_up)
	if wanted_up.length_squared() < 1e-6:
		return turn
	current_up = (current_up - f * f.dot(current_up)).normalized()
	return Basis(f, current_up.signed_angle_to(wanted_up.normalized(), f)) * turn
#endregion
