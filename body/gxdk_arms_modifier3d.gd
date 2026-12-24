#-------------------------------------------------------------------------------
# gxdk_arms_modifier3d.gd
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

class_name GXDKArmsModifier3D
extends SkeletonModifier3D

## GXDK Arms Modifier
##
## Arms of any humanoid following GXDK's XR hands.
##
## It goes as a child of the avatar's [Skeleton3D] ([GXDKPlayerAvatar] creates it). Every frame,
## per side:[br]
## 1. Puts the hand bone at the pose of its [GXDKCollisionHand], with the palm aligned with the
##    GXDK hand's, so GXDK's collisions, grabbing and pointer still work.[br]
## 2. Solves the elbow with [GXDKTwoBoneIK] and [GXDKArmPose]. The elbow points where an arm's
##    would for where the hand is ([member elbow_follow]), the shoulder (the model's clavicle, if
##    it has one) rises with the hand overhead and goes with a long reach ([member shoulder_raise],
##    [member shoulder_reach]), and the arm straightens softly near full extension
##    ([member reach_softness]); if the controller is further than the avatar's arm reaches, the
##    shoulder slides towards it. The forearm turns about its axis with part of the hand's twist
##    (like the radius over the ulna, up to [member forearm_twist_limit]), so the wrist does not
##    twist.[br]
## 3. Copies the fingers of the GXDK hand ([member copy_gxdk_fingers]): each phalanx of
##    the avatar points where the GXDK one points relative to its palm, so it inherits hand
##    tracking, trigger and grip and the finger poses of [GXDKGrabPoint]s, with any skeleton.
##    Without hand tracking it adds the rest curl (more towards the little finger) and removes it
##    when closing. Without a GXDK hand, it closes them itself with the trigger (index) and the
##    grip (middle, ring, little and some thumb). With [member fingers_touch], each finger only
##    closes until it touches what is in front of it (the grabbed object, a handle, a wall).[br]
## 4. Short gestures requested with [method gesture]: [code]&"recoil"[/code] (the palm suddenly
##    opens and moves back towards the shoulder, like a recoil) and [code]&"press"[/code] (the
##    palm opens and moves forward a little, as when resting it on a surface).[br]
## 5. Gives the hand ([method GXDKAvatarCollisionHand.set_avatar_shapes]) the avatar's palm and
##    phalanges as they ended up, so the physical hand collides with the hand that is seen.[br]
## 6. If the hand is covered ([member GXDKAvatarCollisionHand.hand_covered]: a piece wraps it),
##    shrinks the hand bone to [member covered_hand_scale] so the fingers do not poke out of the
##    piece.[br]
## 7. If the hand brings a forearm guide ([member GXDKAvatarCollisionHand.forearm_guide]: a rigid
##    piece that carries hand and forearm), instead of step 2 it puts the wrist on the guide and
##    the forearm along its axis; the arm reaches the elbow by sliding the shoulder and stretching
##    or shrinking lengthwise ([member guided_stretch]).[br]
## 8. If a piece wraps the forearm ([member GXDKAvatarCollisionHand.forearm_thickness] < 1: a
##    sleeve), narrows it around its axis so the skin does not go through it.[br]
## With [member hand_scale] the hand bone gets a uniform scale (palm and fingers, never sheared)
## about the palm's centre, which stays on the GXDK hand's palm.[br]
## The bones come from [GXDKBoneProfile], so it works for VRM, Mixamo or Godot's humanoid.
## [member hand_profile] rolls the copied phalanges for models whose fingers rest rolled otherwise,
## and can copy a finger as a turn from its own rest instead of a direction (thumbs that rest far
## from the GXDK one). The thumb twist of the GXDK hand's pose reaches the avatar's thumb.
## Upper arm, forearm and hand are enough: if fingers are missing (a mitten), the knuckles are
## filled in. In full body it goes after [GXDKFullBodyModifier3D], which already placed the
## shoulders.


#region Constants
const TRIGGER_FINGERS := ["index"]
const GRIP_FINGERS := ["middle", "ring", "little"]
## Rest curl of each finger relative to [member rest_curl] (cascading towards the little finger).
const REST_CASCADE := {"thumb": 0.6, "index": 0.8, "middle": 1.0, "ring": 1.25, "little": 1.5}
## Weight of the rest curl per phalanx (1 base, 2 middle, 3 tip).
const REST_PHALANX := [0.0, 0.8, 1.0, 0.7]
const TRACKERS := ["left_hand", "right_hand"]
const _NO_POSE: Array[Quaternion] = []   # for _close_finger(): the finger's current pose
## Bones of each finger of the GXDK hand (without "Left"/"Right"), in the order of
## [constant GXDKBoneProfile.FINGERS], from the base to the tip.
const GXDK_FINGERS := [
	["ThumbMetacarpal", "ThumbProximal", "ThumbDistal", "ThumbTip"],
	["IndexProximal", "IndexIntermediate", "IndexDistal", "IndexTip"],
	["MiddleProximal", "MiddleIntermediate", "MiddleDistal", "MiddleTip"],
	["RingProximal", "RingIntermediate", "RingDistal", "RingTip"],
	["LittleProximal", "LittleIntermediate", "LittleDistal", "LittleTip"],
]
#endregion


#region Export variables
## Trigger action (if the hand does not give [method GXDKAvatarCollisionHand.get_finger_curl]).
@export var trigger_action := "trigger"
## Grip action (if the hand does not give [method GXDKAvatarCollisionHand.get_finger_curl]).
@export var grip_action := "grip"
## Index curl with the trigger pressed (without a GXDK hand to copy).
@export_range(0.0, 90.0, 1.0, "radians_as_degrees") var trigger_curl := deg_to_rad(55.0)
## Middle, ring and little curl with the grip pressed.
@export_range(0.0, 90.0, 1.0, "radians_as_degrees") var grip_curl := deg_to_rad(75.0)
## Thumb curl with the grip pressed.
@export_range(0.0, 90.0, 1.0, "radians_as_degrees") var thumb_curl := deg_to_rad(30.0)
## Curl of each phalanx with the hand loose (no trigger or grip): a relaxed hand.
@export_range(0.0, 45.0, 1.0, "radians_as_degrees") var rest_curl := deg_to_rad(13.0)
## Part of the hand's twist (relative to the forearm, about its axis) the forearm takes.
## 0 = all in the wrist; 0.6 looks like a real arm.
@export_range(0.0, 1.0, 0.05) var twist_share := 0.6
## Most the forearm turns about its axis with the hand's twist (pronation and supination). The
## twist is followed continuously, so a hand that turns past half a turn does not flip the
## forearm.
@export_range(0.0, 180.0, 1.0, "radians_as_degrees") var forearm_twist_limit := deg_to_rad(110.0)
## Where the elbow points in the avatar's frame: x = outwards, y = up, z = forwards (mirrored per
## side), with the hand in front of the chest.
@export var elbow_direction := Vector3(0.6, -1.0, -0.4)
## How much the elbow direction follows where the hand is (0 = always [member elbow_direction]):
## hanging, the elbow goes back; overhead or behind the back, outwards; across the chest,
## forwards, out of the torso. It also never lines up with the shoulder→hand line, where the
## elbow would flip.
@export_range(0.0, 1.0, 0.05) var elbow_follow := 1.0
## How far the shoulder can slide towards an out-of-reach controller (m).
@export var shoulder_slide := 0.05
## How far the shoulder rises with the hand overhead (m). It turns the model's shoulder bone
## (clavicle), so the skin follows; without one, the arm's root moves.
@export var shoulder_raise := 0.04
## How far the shoulder goes towards the hand as the arm nears full extension (m), before it
## slides with [member shoulder_slide].
@export var shoulder_reach := 0.03
## Fraction of the reach short of full extension from which the arm straightens softly (the
## missing length is stretched, within [member arm_stretch]). 0 = the elbow snaps straight.
@export_range(0.0, 0.3, 0.01) var reach_softness := 0.05
## How much the arm can stretch lengthwise if it still does not reach (1 = none).
@export_range(1.0, 1.5, 0.01) var arm_stretch := 1.25
## If true, the physical hand collides with the avatar's palm and fingers instead of the generic
## GXDK hand's (step 5).
@export var avatar_shapes := true:
	set(value):
		avatar_shapes = value
		if not value:
			for m in hands:
				if m and m.has_method("clear_avatar_shapes"):
					m.clear_avatar_shapes()
## Phalanx collision radius relative to the knuckle spacing.
@export_range(0.2, 0.8, 0.05) var finger_thickness := 0.45
## Minimum phalanx radius (m): with thinner shapes, a fast hand goes through the single-sided
## meshes ([ConcavePolygonShape3D]) of interiors.
@export var min_finger_radius := 0.006
## Minimum palm thickness (m), for the same reason as [member min_finger_radius].
@export var min_palm_thickness := 0.025
## Tip length (beyond the last bone of each finger) relative to the previous phalanx.
@export_range(0.3, 1.2, 0.05) var tip_length := 0.75
## If true, the avatar's fingers copy the GXDK hand's (step 3); if false, or the hand is not a
## [GXDKAvatarCollisionHand], they close with the trigger and the grip.
@export var copy_gxdk_fingers := true
## If true, each finger only closes until it touches what is in front of it (rays along the
## phalanges, on the palm side, against what the hand collides with).
@export var fingers_touch := true
## Steps of the search for each finger's contact point (more = finer and more rays).
@export_range(1, 8) var contact_steps := 6
## How far the contact rays are moved towards the palm, relative to the finger's radius. With 1
## the finger stops right when its skin touches, but a knuckle closer than a radius to the
## surface would leave the ray inside the object.
@export_range(0.0, 1.0, 0.05) var contact_offset := 0.6
## Every how many frames the contact is searched again (in between, each finger closes the same
## as last time). 1 = every frame; the cost is up to ~40 rays per touching finger.
@export_range(1, 6) var contact_refresh := 3
## Scale of the hand bone (and with it the fingers) while the hand is covered (step 6).
@export_range(0.05, 1.0, 0.05) var covered_hand_scale := 0.1
## With a forearm guide (step 7), how much the arm can shrink (x) or stretch (y) lengthwise to
## reach the elbow, after sliding the shoulder.
@export var guided_stretch := Vector2(0.6, 1.4)
## Recoil of the [code]&"recoil"[/code] gesture (m) with strength 0 and with strength 1.
@export var recoil := Vector2(0.035, 0.09)
## How far the hand moves forward in the [code]&"press"[/code] gesture (m).
@export var press_advance := 0.03
#endregion


#region Public variables
## Hands to follow (0 left, 1 right): [GXDKCollisionHand] or [GXDKAvatarCollisionHand].
var hands: Array[Node3D] = [null, null]
## Upper arm and forearm stretched lengthwise, always, without thickening them or enlarging the
## hand: that way an avatar with hands to scale reaches the player's arm length. Set
## before [method configure].
var lengthen := 1.0
## Uniform scale of each hand (palm and fingers) against the model, for models whose hands are
## too big or too small. It scales the hand bone about the palm's centre, which stays on the GXDK
## hand's palm: the wrist moves, the grab does not. A uniform scale passes on to the fingers
## without shearing them, and the fingertips, the contact and the shapes given to the hand follow
## it.
var hand_scale := 1.0:
	set(value):
		hand_scale = maxf(value, 0.01)
		if _configured:
			_scale_hand_frames()
## Microseconds the last finger contact of each hand took (to measure its cost).
var contact_cost_us: Array[int] = [0, 0]
## The model's hand profile: each finger is copied by direction or from its rest
## ([method GXDKHandProfile.get_rest_relative]) and each phalanx then turns about its own axis by
## its roll ([method GXDKHandProfile.get_roll]). Null = by direction and no roll.
var hand_profile: GXDKHandProfile
#endregion


#region Private variables
var _configured := false
var _bones := {}                               # role -> bone index
# Per side: upper arm, forearm and hand bones (-1 without that arm), resolved in configure().
var _upper_arm := PackedInt32Array([-1, -1])
var _lower_arm := PackedInt32Array([-1, -1])
var _hand_bone := PackedInt32Array([-1, -1])
var _length: Array[Vector2] = [Vector2(), Vector2()]
var _hand_offset: Array[Transform3D] = [Transform3D(), Transform3D()]
# Hand bone in its palm frame, with hand_scale; at rest, and the GXDK palm of each side.
var _hand_in_frame: Array[Transform3D] = [Transform3D(), Transform3D()]
var _rest_hand_in_frame: Array[Transform3D] = [Transform3D(), Transform3D()]
var _references: Array[Transform3D] = [Transform3D(), Transform3D()]
# Closing axis of the fingers, in the space of the hand bone.
var _curl_axis: Array[Vector3] = [Vector3.RIGHT, Vector3.RIGHT]
var _palm_refs := [[], []]       # per side: middle, index and little (bone or point in the hand)
# Per side: [[bone index, 0 trigger | 1 grip | 2 thumb, rest (rad)]].
var _fingers := [[], []]
var _chains := [[], []]          # per side: bones of each finger, from the base to the tip
var _chain_finger := [[], []]    # per side and chain: finger index in GXDKBoneProfile.FINGERS
var _tip_local := [[], []]       # per side and chain: from the last phalanx to the tip, its space
var _palmar_local := [[], []]    # per side and chain: towards the palm, in each phalanx's space
# Per side: finger (index in GXDKBoneProfile.FINGERS) -> tip in skeleton space, after the last
# pass (the last phalanx's basis, origin at the tip).
var _tip_pose := [{}, {}]
# Per side, GXDK hand the fingers are copied from: skeleton, version, bones and rest_table().
var _gxdk_skel: Array[Skeleton3D] = [null, null]
var _gxdk_version: Array[int] = [-1, -1]
var _gxdk_idx := [[], []]        # [hand, middle, index, little, GXDK_FINGERS chains...]
var _gxdk_rest := [[], []]
# Avatar palm per side: at rest, and now (wrist, middle, index and little; and its frame).
var _rest_palm: Array[Transform3D] = [Transform3D(), Transform3D()]
var _palm_now: Array[Vector3] = []
var _palm_frame_now: Array[Transform3D] = [Transform3D(), Transform3D()]
# Reused every frame, per side: open and closed chain poses, phalanges given to the hand.
var _open_poses := [[], []]
var _closed_poses := [[], []]
var _shape_phalanges := [[], []]
# One contact ray per side, so each keeps its exclusions between refreshes (setting them rebuilds
# the server's set), and a reused result (Godot 4.8, no Dictionary per ray).
var _rays: Array[PhysicsRayQueryParameters3D] = [_new_ray(), _new_ray()]
var _ray_excluded := [[], []]    # per side: the RIDs last given to its ray's exclude
var _ray_hit := PhysicsIntersectRayResult3D.new()
var _finger_closure := [[], []]  # per side and chain: fraction of the last contact
var _contact_frames: Array[int] = [0, 0]
var _sides := [false, false]     # which sides have a full arm
var _up := Vector3.UP
var _forward := Vector3.BACK
var _left := Vector3.RIGHT
var _meter := 1.0
# Forearm frame of each side: back of the hand in the forearm bone's space and the last
# frame computed in skeleton space (origin at the wrist, -Z towards the hand, +Y towards the
# back of the hand).
var _forearm_back: Array[Vector3] = [Vector3.UP, Vector3.UP]
var _forearm_frame: Array[Transform3D] = [Transform3D(), Transform3D()]
var _forearm_frame_valid: Array[bool] = [false, false]
var _elbow: Array[Vector3] = [Vector3(), Vector3()]   # elbow in skeleton space
var _twist: Array[float] = [0.0, 0.0]          # hand twist over the forearm, unwrapped
var _clavicle: Array[int] = [-1, -1]           # shoulder bone the upper arm hangs from, or -1
# The avatar's palm, in skeleton space.
var _hand_frame: Array[Transform3D] = [Transform3D(), Transform3D()]
# Gesture in progress per side: type, elapsed time, duration and strength (0..1).
var _gesture_type: Array[StringName] = [&"", &""]
var _gesture_t: Array[float] = [0.0, 0.0]
var _gesture_duration: Array[float] = [0.0, 0.0]
var _gesture_strength: Array[float] = [0.0, 0.0]
#endregion


#region Public functions
## Short gesture of a hand ([param side]: 0 left, 1 right): [code]&"recoil"[/code] or
## [code]&"press"[/code]. [param strength] (0..1) gives the recoil's strength.
func gesture(side: int, type: StringName, strength := 0.0) -> void:
	if side < 0 or side > 1:
		return
	_gesture_type[side] = type
	_gesture_t[side] = 0.0
	_gesture_strength[side] = clampf(strength, 0.0, 1.0)
	_gesture_duration[side] = (0.22 + 0.25 * strength) if type == &"recoil" else 0.6


## [param bones]: role -> index ([method GXDKBoneProfile.resolve]). [param references]: frame of
## the palm of each GXDK hand in that hand's space. [param forward] and [param up]: the avatar's,
## in skeleton space. [param meter]: one world metre in skeleton units.
func configure(skel: Skeleton3D, bones: Dictionary, references: Array[Transform3D],
		forward: Vector3, up: Vector3, meter := 1.0) -> void:
	_bones = bones
	_meter = meter
	_up = up.normalized()
	_forward = forward.normalized()
	_left = _up.cross(_forward).normalized()
	_palm_now.resize(8)
	for s in 2:
		var suffix := "_l" if s == 0 else "_r"
		# Upper arm, forearm and hand are enough: a mitten (a single index) lacks middle and
		# little, and the palm points are filled in (_palm_references).
		var missing := ["upper_arm", "lower_arm", "hand"].filter(
			func(p: String) -> bool: return not _bones.has(p + suffix))
		if not missing.is_empty():
			push_warning("GXDKArmsModifier3D: no %s arm (missing %s)" % [suffix, missing])
			continue
		_sides[s] = true
		var upper_arm: int = _bones["upper_arm" + suffix]
		var clavicle: int = _bones.get("shoulder" + suffix, -1)
		_clavicle[s] = clavicle if clavicle >= 0 and skel.get_bone_parent(upper_arm) == clavicle \
			else -1
		var lower_arm: int = _bones["lower_arm" + suffix]
		var hand_bone: int = _bones["hand" + suffix]
		_upper_arm[s] = upper_arm
		_lower_arm[s] = lower_arm
		_hand_bone[s] = hand_bone
		_length[s] = GXDKTwoBoneIK.lengths(skel, upper_arm, lower_arm, hand_bone) * lengthen
		_palm_refs[s] = _palm_references(skel, s)
		var wrist := skel.get_bone_global_rest(hand_bone)
		var frame := GXDKAvatarCollisionHand.palm_frame(wrist.origin, _palm_point(skel, s, 0, true),
			_palm_point(skel, s, 1, true), _palm_point(skel, s, 2, true))
		# When the avatar's anatomical frame is put on the GXDK hand's, the hand bone lands at
		# _hand_offset (in the GXDK hand's space).
		_rest_hand_in_frame[s] = frame.affine_inverse() * wrist
		_references[s] = references[s]
		# Closing axis: turns the fingers (frame Y) towards the palm. On a right hand the palm
		# faces X × Y; on the left one, the other way.
		var palm := frame.basis.z * (1.0 if s == 1 else -1.0)
		_forearm_back[s] = skel.get_bone_global_rest(lower_arm).basis.inverse() * -palm
		var axis := frame.basis.y.cross(palm).normalized()
		_curl_axis[s] = wrist.basis.orthonormalized().inverse() * axis
		_configure_fingers(skel, s, palm)
		_rest_palm[s] = _avatar_rest_palm(skel, s)
		_gxdk_skel[s] = null
	_scale_hand_frames()
	_configured = true


## Forearm frame [param side] (0 left, 1 right) in skeleton space: origin at the wrist, -Z from
## the elbow towards the wrist and +Y towards the back of the hand; null if that arm has not been
## placed yet.
func get_forearm_frame(side: int) -> Variant:
	if side < 0 or side > 1 or not _forearm_frame_valid[side]:
		return null
	return _forearm_frame[side]


## Frame of the avatar's palm [param side] (0 left, 1 right) in skeleton space, like
## [method GXDKAvatarCollisionHand.get_palm_frame] (origin at the palm's centre, Y towards the
## fingers, X towards the index), with the gestures already applied; null if it has not been
## placed yet.
func get_hand_frame(side: int) -> Variant:
	if side < 0 or side > 1 or not _forearm_frame_valid[side]:
		return null
	return _hand_frame[side]


## Tip of finger [param finger] (index in [constant GXDKBoneProfile.FINGERS]: 0 thumb, 1 index…)
## of side [param side] (0 left, 1 right) in skeleton space, as left by the last pass of this
## modifier (fingers included): origin at the tip ([member tip_length] beyond the last bone) and
## the basis of the last phalanx. Null if that arm has not been placed yet or the model has no
## such finger.
func get_fingertip(side: int, finger := 1) -> Variant:
	if side < 0 or side > 1 or not _forearm_frame_valid[side]:
		return null
	return _tip_pose[side].get(finger)


## Elbow [param side] (0 left, 1 right) in skeleton space, or null if that arm has not been placed
## yet.
func get_elbow(side: int) -> Variant:
	if side < 0 or side > 1 or not _forearm_frame_valid[side]:
		return null
	return _elbow[side]


## true if [method configure] found the arm of side [param side] (0 left, 1 right).
func has_side(side: int) -> bool:
	return side >= 0 and side <= 1 and _sides[side]


## Places the fingers of side [param side] of [param skel] (or a copy with the same bones) like
## those of the GXDK hand skeleton [param gxdk], as in game with controllers, but without physics
## or moving the arm. [param twist] is the thumb twist of the pose [param gxdk] has
## ([method GXDKControllerFingersModifier3D.get_thumb_twist]). false if a side or bone is
## missing. For the "GXDK Finger Poses" dock.
func copy_fingers(skel: Skeleton3D, side: int, gxdk: Skeleton3D, twist := 0.0) -> bool:
	if not has_side(side) or gxdk == null:
		return false
	_use_gxdk(gxdk, side)
	if (_gxdk_idx[side] as Array).is_empty():
		return false
	_update_palm(skel, side)
	if fingers_touch:
		_straighten_fingers(skel, side)
	_aim_like_gxdk(skel, side, gxdk, twist, skel == get_skeleton())
	return true


## How far (radians) the base phalanx of finger [param finger] (index in
## [constant GXDKBoneProfile.FINGERS]) of side [param side] of [param skel] rests from the GXDK
## hand [param gxdk]'s, each relative to its palm at rest. A large one on the thumb asks for
## [member GXDKHandProfile.thumb_rest_relative]. 0 if a side or bone is missing.
func get_rest_offset(skel: Skeleton3D, side: int, finger: int, gxdk: Skeleton3D) -> float:
	var c: int = (_chain_finger[side] as Array).find(finger) if has_side(side) else -1
	var idx := GXDKFingerCopy.gxdk_indices(gxdk, side) if gxdk and c >= 0 else []
	if idx.is_empty():
		return 0.0
	return GXDKFingerCopy.rest_offset(skel, _chains[side][c], _avatar_rest_palm(skel, side),
		gxdk, idx[4 + finger], GXDKFingerCopy.gxdk_palm(gxdk, idx, true))


## Bones of the finger [param finger] (index in [constant GXDKBoneProfile.FINGERS]) of side
## [param side], from the base to the tip; empty if the model does not have it.
func get_finger_chain(side: int, finger: int) -> PackedInt32Array:
	var c: int = (_chain_finger[side] as Array).find(finger)
	return _chains[side][c] if c >= 0 else PackedInt32Array()


## Towards the palm (the thumb: its pad) of phalanx [param phalanx] of finger [param finger] of
## side [param side], in [param skel]'s space as posed now. Zero if the model does not have it.
func get_palmar_direction(skel: Skeleton3D, side: int, finger: int, phalanx: int) -> Vector3:
	var c: int = (_chain_finger[side] as Array).find(finger)
	if c < 0 or phalanx >= (_chains[side][c] as PackedInt32Array).size():
		return Vector3.ZERO
	var bone: int = _chains[side][c][phalanx]
	return (skel.get_bone_global_pose(bone).basis.orthonormalized()
		* (_palmar_local[side][c][phalanx] as Vector3)).normalized()


## The hand of side [param side] of [param skel] as its collision shapes now, in skeleton space
## ([method GXDKAvatarCollisionHand.shapes_from_points]; finger = index in
## [constant GXDKBoneProfile.FINGERS]).
func get_hand_shapes(skel: Skeleton3D, side: int) -> Dictionary:
	if not has_side(side):
		return {}
	var out := GXDKAvatarCollisionHand.shapes_from_points(
		skel.get_bone_global_pose(_hand_bone[side]).origin, _palm_point(skel, side, 0),
		_palm_point(skel, side, 1), _palm_point(skel, side, 2),
		GXDKAvatarCollisionHand.finger_points(skel, _chains[side], _tip_local[side], Transform3D()),
		finger_thickness, min_finger_radius, min_palm_thickness)
	for ph: Array in out["phalanges"]:
		ph[3] = _chain_finger[side][ph[3]]
	return out
#endregion


#region Private functions
# The hand bone in its palm frame with hand_scale: a hand scaled k times about the wrist has its
# palm's centre k times further, so the wrist goes k times further from the palm, and the bone's
# basis carries the scale.
func _scale_hand_frames() -> void:
	for s in 2:
		var h := _rest_hand_in_frame[s]
		_hand_in_frame[s] = h if hand_scale == 1.0 \
			else Transform3D(h.basis.scaled(Vector3.ONE * hand_scale), h.origin * hand_scale)
		_hand_offset[s] = _references[s] * _hand_in_frame[s]


## 0..1: how much the gesture weighs now (rises in 40 ms, holds and lets go).
func _gesture_weight(s: int, delta: float) -> float:
	if _gesture_type[s] == &"":
		return 0.0
	_gesture_t[s] += delta
	var t := _gesture_t[s]
	var d := _gesture_duration[s]
	if t >= d:
		_gesture_type[s] = &""
		return 0.0
	return smoothstep(0.0, 0.04, t) * (1.0 - smoothstep(d * 0.45, d, t))


## Finger chains of side [param s]: bones, finger of each chain, tip and palm side of each
## phalanx, and rest curl.
func _configure_fingers(skel: Skeleton3D, s: int, palm: Vector3) -> void:
	var suffix := "_l" if s == 0 else "_r"
	var list := []
	_chains[s] = []
	_chain_finger[s] = []
	_tip_local[s] = []
	_palmar_local[s] = []
	for d in GXDKBoneProfile.FINGERS.size():
		var finger: String = GXDKBoneProfile.FINGERS[d]
		var kind := 2 if finger == "thumb" else (0 if finger in TRIGGER_FINGERS else 1)
		var chain := PackedInt32Array()
		for k in range(1, 4):
			if _bones.has(finger + suffix + str(k)):
				chain.append(_bones[finger + suffix + str(k)])
				list.append([_bones[finger + suffix + str(k)], kind,
					rest_curl * REST_CASCADE.get(finger, 1.0) * REST_PHALANX[k]])
		if chain.size() < 2:
			continue
		_chains[s].append(chain)
		_chain_finger[s].append(d)
		var n := chain.size()
		var last := skel.get_bone_global_rest(chain[n - 1])
		var segment := last.origin - skel.get_bone_global_rest(chain[n - 2]).origin
		_tip_local[s].append(last.basis.orthonormalized().inverse() * segment * tip_length)
		var to_palm: Array[Vector3] = []
		var index_base := _palm_point(skel, s, 1, true)
		for k in n:
			var r := skel.get_bone_global_rest(chain[k])
			var toward := palm
			if finger == "thumb":
				# The thumb's pad faces the palm and the index.
				var next := skel.get_bone_global_rest(chain[k + 1]).origin if k + 1 < n \
					else r.origin + segment
				var phalanx_axis := (next - r.origin).normalized()
				var to_index := index_base - r.origin
				to_index = (to_index - phalanx_axis * to_index.dot(phalanx_axis)).normalized()
				toward = (palm + to_index).normalized()
			to_palm.append(r.basis.orthonormalized().inverse() * toward)
		_palmar_local[s].append(to_palm)
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_fingers[s] = list
	_open_poses[s] = []
	_closed_poses[s] = []
	for chain: PackedInt32Array in _chains[s]:
		var rotations: Array[Quaternion] = []
		rotations.resize(chain.size())
		_open_poses[s].append(rotations)
		_closed_poses[s].append(rotations.duplicate())


## Middle, index and little of the palm of side [param s]: the index of their first bone or, if
## the model does not have it, a fixed point in the hand bone's space. Without a middle finger,
## the knuckles land on the first finger there is (without fingers, at 0.4 of the forearm beyond
## the wrist); without index or little, both go to each side of the knuckles, with the index
## forwards (the palm down in the T pose) and a width of 0.75 of the palm's length.
func _palm_references(skel: Skeleton3D, s: int) -> Array:
	var suffix := "_l" if s == 0 else "_r"
	var r := []
	for finger in ["middle", "index", "little"]:
		r.append(_bones.get(finger + suffix + "1", -1))
	if r[0] >= 0 and r[1] >= 0 and r[2] >= 0:
		return r
	var wrist := skel.get_bone_global_rest(_bones["hand" + suffix])
	var knuckles := Vector3.INF
	for finger in ["middle", "ring", "index", "little"]:
		if _bones.has(finger + suffix + "1"):
			knuckles = skel.get_bone_global_rest(_bones[finger + suffix + "1"]).origin
			break
	if knuckles == Vector3.INF:
		knuckles = wrist.origin + (wrist.origin
			- skel.get_bone_global_rest(_bones["lower_arm" + suffix]).origin) * 0.4
	var palm_length := knuckles - wrist.origin
	var axis := palm_length.normalized()
	var to_index := _forward
	if r[1] >= 0 and r[2] >= 0:
		to_index = skel.get_bone_global_rest(r[1]).origin - skel.get_bone_global_rest(r[2]).origin
	to_index = (to_index - axis * to_index.dot(axis)).normalized() * palm_length.length() * 0.375
	var points := [knuckles, knuckles + to_index, knuckles - to_index]
	var to_hand := wrist.affine_inverse()
	var fill := [r[0] < 0, r[1] < 0 or r[2] < 0, r[1] < 0 or r[2] < 0]
	for k in 3:
		if fill[k]:
			r[k] = to_hand * (points[k] as Vector3)
	return r


## Point [param k] of the palm of side [param s] (0 middle, 1 index, 2 little) in skeleton space,
## in the current pose or at rest.
func _palm_point(skel: Skeleton3D, s: int, k: int, rest := false) -> Vector3:
	var r: Variant = _palm_refs[s][k]
	if r is int:
		return (skel.get_bone_global_rest(r) if rest else skel.get_bone_global_pose(r)).origin
	var hb := _hand_bone[s]
	return (skel.get_bone_global_rest(hb) if rest else skel.get_bone_global_pose(hb)) \
		* (r as Vector3)


## Side [param s]'s palm as the hand bone is now (the fingers do not move it), read many times.
func _update_palm(skel: Skeleton3D, s: int) -> void:
	_palm_now[4 * s] = skel.get_bone_global_pose(_hand_bone[s]).origin
	for k in 3:
		_palm_now[4 * s + 1 + k] = _palm_point(skel, s, k)
	_palm_frame_now[s] = GXDKAvatarCollisionHand.palm_frame(_palm_now[4 * s],
		_palm_now[4 * s + 1], _palm_now[4 * s + 2], _palm_now[4 * s + 3])


func _process_modification() -> void:
	var skel := get_skeleton()
	if not _configured or not skel:
		return
	var inv := skel.global_transform.affine_inverse()
	for s in 2:
		var hand := hands[s]
		if not _sides[s] or not hand or not hand.is_inside_tree():
			if _sides[s]:
				GXDKBoneStretch.reset(skel, _upper_arm[s])
				GXDKBoneStretch.reset(skel, _lower_arm[s])
			continue
		# With hand tracking, the real palm (from the joints) rules over the GXDK hand's rest
		# palm.
		var offset := _hand_offset[s]
		if hand.has_method("get_live_palm_frame"):
			var live: Variant = hand.get_live_palm_frame()
			if live is Transform3D:
				offset = (live as Transform3D) * _hand_in_frame[s]
		var target: Transform3D = inv * hand.global_transform * offset
		var weight := _gesture_weight(s, get_process_delta_time())
		if weight > 0.0:
			var shoulder := skel.get_bone_global_pose(_upper_arm[s]).origin
			var to_shoulder := (shoulder - target.origin).normalized()
			if _gesture_type[s] == &"recoil":
				target.origin += to_shoulder * lerpf(recoil.x, recoil.y, _gesture_strength[s]) \
					* _meter * weight
			else:
				target.origin -= to_shoulder * press_advance * _meter * weight
		var outward := _left * (1.0 if s == 0 else -1.0)
		var hb := _hand_bone[s]
		var lower_arm := _lower_arm[s]
		var bas := target.basis.orthonormalized()
		var guide: Variant = _forearm_guide(hand, inv)
		if guide != null:
			target.origin = _guided_arm(skel, s, guide as Transform3D)
		else:
			var upper_arm := _upper_arm[s]
			GXDKArmPose.follow_shoulder(skel, _clavicle[s], upper_arm, target.origin,
				_length[s].x + _length[s].y, _up, shoulder_raise * _meter, shoulder_reach * _meter)
			var pole := GXDKArmPose.elbow_pole(elbow_direction, elbow_follow,
				target.origin - skel.get_bone_global_pose(upper_arm).origin, outward, _up, _forward)
			GXDKTwoBoneIK.solve(skel, upper_arm, lower_arm, hb, _length[s], target.origin, pole,
				true, shoulder_slide * _meter, arm_stretch, lengthen, reach_softness)
			_twist[s] = GXDKArmPose.share_twist(skel, lower_arm, hb, bas, _twist[s], twist_share,
				forearm_twist_limit)
		_narrow_forearm(skel, lower_arm, hb, hand)
		var hand_pose := Transform3D(bas, target.origin) if hand_scale == 1.0 \
			else Transform3D(bas.scaled(Vector3.ONE * hand_scale), target.origin)
		skel.set_bone_global_pose(hb, hand_pose)
		_update_palm(skel, s)
		_place_fingers(skel, s, hand, bas, weight)
		_store_forearm_frame(skel, s, lower_arm, hb)
		_hand_frame[s] = hand_pose * _hand_in_frame[s].affine_inverse()
		_pass_shapes(skel, s, hand)
		_store_tips(skel, s)
		if hand.get(&"hand_covered") == true:
			skel.set_bone_global_pose(hb,
				Transform3D(bas.scaled(Vector3.ONE * covered_hand_scale), target.origin))


# Keeps the fingertips of side [param s] as the fingers were just placed (see get_fingertip()).
func _store_tips(skel: Skeleton3D, s: int) -> void:
	var tips: Dictionary = _tip_pose[s]
	for c in _chains[s].size():
		var chain: PackedInt32Array = _chains[s][c]
		var last := skel.get_bone_global_pose(chain[chain.size() - 1])
		var tip := last.origin + last.basis * (_tip_local[s][c] as Vector3)
		tips[_chain_finger[s][c]] = Transform3D(last.basis.orthonormalized(), tip)


## Step 8: with [member GXDKAvatarCollisionHand.forearm_thickness] < 1 (a sleeve wraps it),
## narrows the forearm's mesh around its axis, without changing its length or twist. The bone is
## not scaled ([GXDKBoneStretch]), so the hand does not inherit it.
func _narrow_forearm(skel: Skeleton3D, lower_arm: int, hand_bone: int, hand: Node3D) -> void:
	var f: Variant = hand.get(&"forearm_thickness")
	var k := clampf(f as float, 0.2, 1.0) if f is float else 1.0
	GXDKBoneStretch.set_thickness(skel, lower_arm, hand_bone, 1.0 if k >= 0.999 else k)


## The hand's forearm guide (step 7) in skeleton space, or null if there is none.
func _forearm_guide(hand: Node3D, inv: Transform3D) -> Variant:
	var c: Variant = hand.get(&"forearm_guide")
	if not (c is Callable) or not (c as Callable).is_valid():
		return null
	var m: Variant = (c as Callable).call()
	if not (m is Transform3D):
		return null
	var g := inv * (m as Transform3D)
	return Transform3D(g.basis.orthonormalized(), g.origin)


## Step 7: wrist on the guide and forearm along its +Z; the arm, from the shoulder (slid up to
## [member shoulder_slide]) to the elbow, shrunk or stretched lengthwise. Returns where the wrist
## ends up.
func _guided_arm(skel: Skeleton3D, s: int, guide: Transform3D) -> Vector3:
	var upper_arm := _upper_arm[s]
	var lower_arm := _lower_arm[s]
	var wrist := guide.origin
	var elbow := wrist + guide.basis.z * _length[s].y
	var shoulder := skel.get_bone_global_pose(upper_arm).origin
	var v := elbow - shoulder
	var arm_length := _length[s].x
	if v.length() > arm_length * guided_stretch.y:
		shoulder += v.normalized() * minf(v.length() - arm_length * guided_stretch.y,
			shoulder_slide * _meter)
		v = elbow - shoulder
	elif v.length() < arm_length:
		# The shoulder, which is not seen, retracts along the arm by what used to be shrunk
		# (`guided_stretch.x`): a short upper arm made the forearm poke out of the piece (and,
		# while the arm bones were scaled, sheared it; GXDKBoneStretch no longer does).
		shoulder -= v.normalized() * minf(arm_length - v.length(),
			arm_length * (1.0 - guided_stretch.x))
		v = elbow - shoulder
	var k := clampf(v.length() / maxf(arm_length, 1e-5), guided_stretch.x, guided_stretch.y)
	var real_elbow := shoulder + v.normalized() * arm_length * k
	var real_wrist := real_elbow - guide.basis.z * _length[s].y
	GXDKTwoBoneIK.aim_bone(skel, upper_arm, lower_arm, shoulder, real_elbow, k * lengthen)
	GXDKTwoBoneIK.aim_bone(skel, lower_arm, _hand_bone[s], real_elbow, real_wrist, lengthen)
	return real_wrist


## Palm (box from the wrist to the knuckles) and phalanges (capsules, with the tip lengthened
## beyond the last bone) of the avatar, in the hand's space, for its collision: what
## [method GXDKAvatarCollisionHand.shapes_from_points] gives, in buffers reused every frame.
func _pass_shapes(skel: Skeleton3D, s: int, hand: Node3D) -> void:
	if not avatar_shapes or not hand.has_method("set_avatar_shapes"):
		return
	var to_hand := hand.global_transform.affine_inverse() * skel.global_transform
	var wrist := to_hand * skel.get_bone_global_pose(_hand_bone[s]).origin
	var middle := to_hand * _palm_now[4 * s + 1]
	var index := to_hand * _palm_now[4 * s + 2]
	var little := to_hand * _palm_now[4 * s + 3]
	var width := index.distance_to(little)
	var r := maxf(finger_thickness * width / 3.0, min_finger_radius)
	GXDKAvatarCollisionHand.phalanges_into(skel, _chains[s], _tip_local[s], to_hand, r,
		_shape_phalanges[s])
	hand.set_avatar_shapes(GXDKAvatarCollisionHand.palm_frame(wrist, middle, index, little),
		Vector3(width + 2.0 * r, wrist.distance_to(middle), maxf(3.0 * r, min_palm_thickness)),
		_shape_phalanges[s])


## Forearm frame in skeleton space: origin at the wrist, -Z from the elbow towards the wrist and
## +Y towards the back of the hand, with the twist the forearm carries.
func _store_forearm_frame(skel: Skeleton3D, s: int, lower_arm: int, hand_bone: int) -> void:
	var g := skel.get_bone_global_pose(lower_arm)
	var wrist := skel.get_bone_global_pose(hand_bone).origin
	var f := wrist - g.origin
	if f.length_squared() < 1e-10:
		return
	f = f.normalized()
	var back := g.basis * _forearm_back[s]
	back = (back - f * f.dot(back))
	if back.length_squared() < 1e-10:
		return
	back = back.normalized()
	_forearm_frame[s] = Transform3D(Basis(back.cross(-f), back, -f), wrist)
	_elbow[s] = g.origin
	_forearm_frame_valid[s] = true


## Step 3: fingers copied from the GXDK hand (or closed with trigger and grip) and, with
## [member fingers_touch], resting on what they touch. [param open_amount] (0..1) straightens
## them (gestures).
func _place_fingers(skel: Skeleton3D, s: int, hand: Node3D, bas: Basis,
		open_amount: float) -> void:
	# Fingers stretched along the palm (the thumb, as the model has it): the contact starts from
	# there. The model's pose is no good: if it has the fingers curled and they already touch, the
	# finger would stay inside the object.
	if fingers_touch:
		_straighten_fingers(skel, s)
	var open_poses: Array = _open_poses[s]
	for c in _chains[s].size():
		var chain: PackedInt32Array = _chains[s][c]
		var rot: Array[Quaternion] = open_poses[c]
		for k in chain.size():
			rot[k] = skel.get_bone_pose_rotation(chain[k])
	if not (copy_gxdk_fingers and _copy_gxdk_fingers(skel, s, hand, bas * _curl_axis[s],
			open_amount, open_poses)):
		_move_fingers(skel, s, bas * _curl_axis[s], open_amount)
	if fingers_touch and hand is CollisionObject3D:
		_contact_frames[s] -= 1
		if _contact_frames[s] <= 0 or _finger_closure[s].size() != _chains[s].size():
			_contact_frames[s] = contact_refresh
			var t0 := Time.get_ticks_usec()
			_rest_fingers(skel, s, hand as CollisionObject3D, open_poses)
			contact_cost_us[s] = Time.get_ticks_usec() - t0
		else:
			for c in _chains[s].size():
				_close_finger(skel, s, c, open_poses[c], _finger_closure[s][c], _NO_POSE)


## Each finger phalanx turns the minimum to point along the palm, from the wrist to the
## knuckles; the thumb, to lie in the palm's plane (at rest its pad falls in front of it, inside
## what the palm touches).
func _straighten_fingers(skel: Skeleton3D, s: int) -> void:
	var along := _palm_now[4 * s + 1] - _palm_now[4 * s]
	if along.length_squared() < 1e-12:
		return
	along = along.normalized()
	var frame := _palm_frame_now[s]
	var palm := frame.basis.z * (1.0 if s == 1 else -1.0)
	for c in _chains[s].size():
		var chain: PackedInt32Array = _chains[s][c]
		var thumb: bool = _chain_finger[s][c] == 0
		var n := chain.size()
		for k in n:
			var t := skel.get_bone_global_pose(chain[k])
			var now: Vector3 = (skel.get_bone_global_pose(chain[k + 1]).origin - t.origin) \
				if k + 1 < n else t.basis * (_tip_local[s][c] as Vector3)
			if now.length_squared() < 1e-12:
				continue
			var toward := along
			if thumb:
				toward = now - palm * now.dot(palm)
				if toward.length_squared() < 1e-12:
					continue
				toward = toward.normalized()
			var turn := Quaternion(now.normalized(), toward)
			GXDKFingerCopy.rotate_bone_global(skel, chain[k], Basis(turn))


## Each phalanx of the avatar turns (the minimum) until it points, relative to the avatar's palm,
## where the GXDK one points relative to its own ([method _aim_like_gxdk]). false if there is no
## GXDK hand to copy.
func _copy_gxdk_fingers(skel: Skeleton3D, s: int, hand: Node3D, axis: Vector3,
		open_amount: float, open_poses: Array) -> bool:
	var avatar_hand := hand as GXDKAvatarCollisionHand
	if avatar_hand == null:
		return false
	var g := avatar_hand.get_hand_skeleton()
	if g == null or not g.is_inside_tree():
		return false
	_use_gxdk(g, s)
	var idx: Array = _gxdk_idx[s]
	if idx.is_empty():
		return false
	_aim_like_gxdk(skel, s, g, GXDKFingerCopy.thumb_twist(avatar_hand), true)
	# Without hand tracking or a grabbed object's pose, the GXDK model's relaxed hand is almost
	# straight: the rest curl is added, and it goes away when closing. With
	# GXDKControllerFingersModifier3D the GXDK hand already brings its controller pose.
	if not avatar_hand.get_is_hand_tracking() and avatar_hand.get_current_finger_poses() == null \
			and avatar_hand.get_controller_fingers_modifier() == null:
		var curl := avatar_hand.get_finger_curl().clamp(Vector2.ZERO, Vector2.ONE)
		var curls := [curl.x, curl.y, curl.y]
		axis = axis.normalized()
		for e in _fingers[s]:
			var ang: float = e[2] * (1.0 - curls[e[1]])
			if absf(ang) < 1e-4:
				continue
			GXDKFingerCopy.rotate_bone_global(skel, e[0], Basis(axis, ang))
	if open_amount > 0.0:
		for c in _chains[s].size():
			var chain: PackedInt32Array = _chains[s][c]
			for k in chain.size():
				var q: Quaternion = open_poses[c][k]
				skel.set_bone_pose_rotation(chain[k],
					skel.get_bone_pose_rotation(chain[k]).slerp(q, open_amount))
	return true


## The avatar's palm frame of side [param s] at rest.
func _avatar_rest_palm(skel: Skeleton3D, s: int) -> Transform3D:
	return GXDKAvatarCollisionHand.palm_frame(skel.get_bone_global_rest(_hand_bone[s]).origin,
		_palm_point(skel, s, 0, true), _palm_point(skel, s, 1, true),
		_palm_point(skel, s, 2, true))


## Finds the bones of GXDK hand [param g] on side [param s] again if it is another one or changed.
func _use_gxdk(g: Skeleton3D, s: int) -> void:
	if g == _gxdk_skel[s] and g.get_version() == _gxdk_version[s]:
		return
	_gxdk_skel[s] = g
	_gxdk_version[s] = g.get_version()
	_gxdk_idx[s] = GXDKFingerCopy.gxdk_indices(g, s)
	_gxdk_rest[s] = []


## The copy of [method _copy_gxdk_fingers] from [param g] ([method GXDKFingerCopy.aim]): by
## direction or from rest, then the roll of [member hand_profile] and the GXDK thumb's
## [param twist], with the palm of _update_palm(). [param cached]: [param skel] is this
## modifier's skeleton, whose rest table is kept.
func _aim_like_gxdk(skel: Skeleton3D, s: int, g: Skeleton3D, twist := 0.0,
		cached := false) -> void:
	var rest_palm := _rest_palm[s] if cached else _avatar_rest_palm(skel, s)
	var rest: Array = _gxdk_rest[s] if cached else []
	if cached and rest.is_empty():
		rest = GXDKFingerCopy.rest_table(skel, g, _gxdk_idx[s], _chains[s], _chain_finger[s],
			_tip_local[s], rest_palm)
		_gxdk_rest[s] = rest
	GXDKFingerCopy.aim(skel, s, g, _gxdk_idx[s], _chains[s], _chain_finger[s], _tip_local[s],
		_palm_frame_now[s], rest_palm, hand_profile, twist, rest)


# Contact ray: it also counts if it starts inside something (a finger that is already inside
# must not close any further).
static func _new_ray() -> PhysicsRayQueryParameters3D:
	var r := PhysicsRayQueryParameters3D.new()
	r.hit_from_inside = true
	return r


## Each finger closes (from its [param open_poses] pose to the one it has) only until it touches
## what collides with the hand: first the whole pose is checked and, if it touches, the fraction
## is searched.
func _rest_fingers(skel: Skeleton3D, s: int, hand: CollisionObject3D,
		open_poses: Array) -> void:
	if not skel.is_inside_tree():
		return
	var space := skel.get_world_3d().direct_space_state
	if space == null:
		return
	var ray := _rays[s]
	ray.collision_mask = hand.collision_mask
	var hand_rid := hand.get_rid()
	var parent_rid := RID()
	if hand.has_method("get_collision_parent"):
		var parent: CollisionObject3D = hand.get_collision_parent()
		if parent:
			parent_rid = parent.get_rid()
	var excluded: Array = _ray_excluded[s]
	if excluded.size() != 2 or excluded[0] != hand_rid or excluded[1] != parent_rid:
		_ray_excluded[s] = [hand_rid, parent_rid]
		var rids: Array[RID] = [hand_rid]
		if parent_rid.is_valid():
			rids.append(parent_rid)
		ray.exclude = rids
	var width := _palm_now[4 * s + 2].distance_to(_palm_now[4 * s + 3])
	var sc := skel.global_basis.get_scale().x
	var r := maxf(finger_thickness * width / 3.0, min_finger_radius / maxf(sc, 1e-4)) \
		* contact_offset
	# What is held with a soft GXDKShapeGrabPoint lets the fingers sink: the rays go along the
	# back.
	var pickup := hand.get("_pickup") as GXDKPickup
	var point := pickup.get_picked_up_grab_point() as GXDKShapeGrabPoint if pickup else null
	if point:
		r -= point.finger_sink / maxf(sc, 1e-4)
	_finger_closure[s].resize(_chains[s].size())
	for c in _chains[s].size():
		_finger_closure[s][c] = 1.0
		if not _finger_hits(skel, s, c, space, r):
			continue
		var chain: PackedInt32Array = _chains[s][c]
		var closed: Array[Quaternion] = _closed_poses[s][c]
		for k in chain.size():
			closed[k] = skel.get_bone_pose_rotation(chain[k])
		# If it also touches straight: with the fingers pointing at a wall (the finger's axis
		# crosses it) it is left as it was, because curling delays the tip; with the palm flat on
		# it (it only grazes it on the palm side) it stays straight, because curled the tip would
		# go in.
		_close_finger(skel, s, c, open_poses[c], 0.0, closed)
		if _finger_hits(skel, s, c, space, r):
			if _finger_hits(skel, s, c, space, 0.0):
				_close_finger(skel, s, c, open_poses[c], 1.0, closed)
			else:
				_finger_closure[s][c] = 0.0
			continue
		var lo := 0.0
		var hi := 1.0
		for _step in contact_steps:
			var f := (lo + hi) * 0.5
			_close_finger(skel, s, c, open_poses[c], f, closed)
			if _finger_hits(skel, s, c, space, r):
				hi = f
			else:
				lo = f
		_close_finger(skel, s, c, open_poses[c], lo, closed)
		_finger_closure[s][c] = lo


## Leaves finger [param c] at fraction [param f] between [param open_pose] and [param closed]
## ([constant _NO_POSE]: the pose it has now).
func _close_finger(skel: Skeleton3D, s: int, c: int, open_pose: Array, f: float,
		closed: Array[Quaternion]) -> void:
	if f >= 1.0 and closed.is_empty():
		return
	var chain: PackedInt32Array = _chains[s][c]
	for k in chain.size():
		var end: Quaternion = closed[k] if not closed.is_empty() \
			else skel.get_bone_pose_rotation(chain[k])
		skel.set_bone_pose_rotation(chain[k], (open_pose[k] as Quaternion).slerp(end, f))


## true if a phalanx of finger [param c] (with its tip), moved [param r] towards the palm,
## crosses something.
func _finger_hits(skel: Skeleton3D, s: int, c: int, space: PhysicsDirectSpaceState3D,
		r: float) -> bool:
	var chain: PackedInt32Array = _chains[s][c]
	var n := chain.size()
	var ray := _rays[s]
	var to_world := skel.global_transform
	var previous := Vector3()
	var side := Vector3()
	for k in n + 1:
		var point: Vector3
		if k < n:
			var t := skel.get_bone_global_pose(chain[k])
			point = t.origin
			if k > 0:
				ray.from = to_world * (previous + side * r)
				ray.to = to_world * (point + side * r)
				if space.intersect_ray_into(ray, _ray_hit):
					return true
			side = (t.basis.orthonormalized() * _palmar_local[s][c][k]).normalized()
		else:
			var t := skel.get_bone_global_pose(chain[n - 1])
			point = t.origin + t.basis * _tip_local[s][c]
			ray.from = to_world * (previous + side * r)
			ray.to = to_world * (point + side * r)
			if space.intersect_ray_into(ray, _ray_hit):
				return true
		previous = point
	return false


## [param open_amount] (0..1) takes the fingers towards straight and somewhat open (gestures).
func _move_fingers(skel: Skeleton3D, s: int, axis: Vector3, open_amount := 0.0) -> void:
	var curl := Vector2()
	var hand := hands[s]
	if hand and hand.has_method("get_finger_curl"):
		curl = hand.get_finger_curl()
	else:
		var tracker := XRServer.get_tracker(TRACKERS[s]) as XRControllerTracker
		if tracker:
			var g: Variant = tracker.get_input(trigger_action)
			var r: Variant = tracker.get_input(grip_action)
			curl = Vector2(g if g is float else 0.0, r if r is float else 0.0)
	curl = curl.clamp(Vector2.ZERO, Vector2.ONE)
	open_amount = clampf(open_amount, 0.0, 1.0)
	axis = axis.normalized()
	for e in _fingers[s]:
		# From the rest curl to the closing one (trigger, grip or thumb); the gesture opens the
		# fingers extra.
		var top: float = trigger_curl if e[1] == 0 else (grip_curl if e[1] == 1 else thumb_curl)
		var ang := lerpf(e[2], maxf(top, e[2]), curl.x if e[1] == 0 else curl.y)
		ang = lerpf(ang, -deg_to_rad(6.0), open_amount)
		if absf(ang) < 1e-4:
			continue
		var i: int = e[0]
		GXDKFingerCopy.rotate_bone_global(skel, i, Basis(axis, ang))

#endregion
