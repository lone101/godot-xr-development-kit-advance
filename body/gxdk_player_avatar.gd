#-------------------------------------------------------------------------------
# gxdk_player_avatar.gd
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
class_name GXDKPlayerAvatar
extends Node3D

## GXDK Player Avatar
##
## How the player looks in the GXDK XR rig: hands only, IK arms or a full body.
##
## It goes as a child of the GXDK rig's [XROrigin3D] (it already comes in
## [code]body/gxdk_avatar_character_body_3d.tscn[/code]). It works for any humanoid: the bones are
## detected with [GXDKBoneProfile] and the model's forward from the feet.[br]
## - [code]GXDK_HANDS[/code]: no model; the GXDK hands are seen as always.[br]
## - [code]IK_ARMS[/code]: [member arms_scene] on a virtual torso under the camera (shoulders
##   [member shoulder_drop] below the eyes, turning with the head) and [GXDKArmsModifier3D].[br]
## - [code]FULL_BODY[/code]: [member body_scene] standing on the player's floor, scaled to their
##   eye height; [GXDKFullBodyModifier3D] (torso, head and legs) and then
##   [GXDKArmsModifier3D].[br]
## [member mode] is the one choice of what is drawn (KIT-41): outside [code]GXDK_HANDS[/code]
## the hands at [member left_hand_path] and [member right_hand_path] stop drawing their own mesh
## and ghost hand ([method GXDKCollisionHand.set_visuals_hidden_by]; nothing they save is
## written) but keep collision, grabbing and pointer, and they show again when the avatar goes
## back to [code]GXDK_HANDS[/code], has no usable model or leaves the tree. The mode can be
## changed in game with [member mode]. In the editor ([code]@tool[/code]) it shows the same as
## the game, with the model at rest; the model has no owner, so it is not saved in the scene.


#region Signals
## Emitted when a mode is applied (the one that really applies: without a model,
## [code]GXDK_HANDS[/code]).
signal mode_changed(mode: Mode)
## The avatar's arms are already placed this frame (after the IK): the moment to read
## [method get_forearm_frame] to mount something on them.
signal forearms_placed
## The full body sat down ([param seated] true) or stood up ([member posture]).
signal seated_changed(seated: bool)
#endregion


#region Enums
## How the player looks.
enum Mode { GXDK_HANDS, IK_ARMS, FULL_BODY }
## Full body posture: standing (crouches if the head goes down), seated, or from the head's
## height relative to the standing one.
enum Posture { STANDING, SEATED, AUTO }
#endregion


#region Constants
const GXDK_HAND_SCENES := [
	"res://addons/gxdk_advance/hands/gltf/LeftHandHumanoid.gltf",
	"res://addons/gxdk_advance/hands/gltf/RightHandHumanoid.gltf"]
## Group of the avatars in the tree: two on the same hands, the first in tree order draws them.
const AVATAR_GROUP := &"gxdk_player_avatars"
## Metadata that marks the model an avatar built under itself. A script reload in the editor
## makes a new script instance that has forgotten [member _model]: the rebuild finds the old model
## by this mark and frees it instead of leaving it orphaned next to the new one.
const MODEL_META := &"_gxdk_avatar_model"
#endregion


#region Export variables
## How the player looks (see the class description).
@export var mode := Mode.GXDK_HANDS:
	set(value):
		mode = value
		_request_rebuild()
		update_configuration_warnings()
## Arms-only model (with its humanoid skeleton) for [code]IK_ARMS[/code].
@export var arms_scene: PackedScene:
	set(value):
		arms_scene = value
		_request_rebuild()
		update_configuration_warnings()
## Full body model (humanoid with legs) for [code]FULL_BODY[/code].
@export var body_scene: PackedScene:
	set(value):
		body_scene = value
		_request_rebuild()
		update_configuration_warnings()
## Optional: sets by hand which bone plays each role. Without a profile they are detected.
@export var bone_profile: GXDKBoneProfile
## Optional: controller finger poses and finger roll of [member arms_scene]'s hands (made with
## the editor's "GXDK Finger Poses" dock). Empty = the kit's poses and no roll.
@export var arms_hand_profile: GXDKHandProfile:
	set(value):
		arms_hand_profile = value
		_apply_hand_profile()
		_check_hand_skin()
## Optional: the same for [member body_scene]'s hands.
@export var body_hand_profile: GXDKHandProfile:
	set(value):
		body_hand_profile = value
		_apply_hand_profile()
		_check_hand_skin()
## The player's XR camera.
@export var camera_path: NodePath = ^"../XRCamera3D":
	set(value):
		camera_path = value
		_request_rebuild()
		update_configuration_warnings()
## GXDK left hand: the [GXDKCollisionHand] this avatar draws in every [member mode] (a
## [GXDKAvatarCollisionHand] for everything the arms and the body can do).
@export var left_hand_path: NodePath = ^"../LeftCollisionHand":
	set(value):
		left_hand_path = value
		_request_rebuild()
		update_configuration_warnings()
## GXDK right hand, see [member left_hand_path].
@export var right_hand_path: NodePath = ^"../RightCollisionHand":
	set(value):
		right_hand_path = value
		_request_rebuild()
		update_configuration_warnings()
## The model's forward in its own space. (0, 0, 0) = detect it from the feet (or +Z).
@export var model_forward := Vector3.ZERO
## Whether the avatar's body or arms cast a shadow (can be changed in game). The head hidden by
## [member hide_head] casts it too: its separate mesh becomes
## [constant GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY] (KIT-13). Off by default
## because of the cost of the shadow pass on the Quest. Whatever the model brings without a
## shadow stays without one.
@export var cast_shadows := false:
	set(value):
		cast_shadows = value
		if _model != null and is_instance_valid(_model):
			_apply_shadows()

@export_group("Arms")
## Vertical distance from the eyes to the shoulders (m).
@export var shoulder_drop := 0.27
## How far behind the eyes the shoulders are (m).
@export var shoulder_back := 0.07
## Scale of the arms model (arms of an avatar shorter or more stylised than the player).
@export_range(0.5, 2.0, 0.01) var arms_scale := 1.0:
	set(value):
		arms_scale = value
		_request_rebuild()
## The player's real arm length, from the shoulder to the wrist (m), measured with a calibration.
## With > 0 it replaces [member arms_scale]: the model is scaled so its arm measures the same and
## does not need stretching when the arm is fully extended. 0 = use [member arms_scale].
@export_range(0.0, 1.0, 0.005, "suffix:m") var player_arm_length := 0.0:
	set(value):
		player_arm_length = value
		_request_rebuild()
## Whether [member player_arm_length] scales the arms model. Off, the arms only use
## [member arms_scale], like the full body: for stylised models with short arms and big hands,
## which can't reach the real arm without giant hands or thin stretched arms.
@export var scale_by_arm_length := true:
	set(value):
		scale_by_arm_length = value
		_request_rebuild()
## Length of the player's hand, from the wrist to the middle finger's tip (m). 0 = estimate it
## from the arm with [member hand_ratio].
@export_range(0.0, 0.3, 0.005, "suffix:m") var player_hand_length := 0.0:
	set(value):
		player_hand_length = value
		_request_rebuild()
## Hand / arm (wrist→middle tip over shoulder→wrist) of the player when there is no
## [member player_hand_length]; in an adult it is around 0.30 (less leaves the hand thinner).
## With big arm scales, the model is scaled so the hand measures that and the upper arm and the
## forearm are lengthened up to the requested length, without thickening. 0 = scale
## the whole model (hands included).
@export_range(0.0, 0.5, 0.01) var hand_ratio := 0.30:
	set(value):
		hand_ratio = value
		_request_rebuild()
## How much the upper arm and the forearm can be lengthened at most to keep the hand to scale.
@export_range(1.0, 2.0, 0.01) var max_arm_lengthen := 1.6:
	set(value):
		max_arm_lengthen = value
		_request_rebuild()
## Uniform scale of the hands (palm and fingers) on top of the arms model's, for models whose
## hands are out of proportion; with [member hand_ratio] or [member player_hand_length] the hand
## first gets that size. See [member body_hand_scale].
@export_range(0.5, 2.0, 0.01) var arms_hand_scale := 1.0:
	set(value):
		arms_hand_scale = value
		_apply_hand_scale()
## How fast the virtual torso follows the head's yaw (1/s).
@export var yaw_follow_speed := 6.0

@export_group("Full body")
## Uniform scale of the full body's hands (palm and fingers) against the model, for models with
## oversized or undersized hands. The hand bone is scaled about the palm's centre, which stays on
## the GXDK hand's palm (the grab and the grab points do not move); the fingers inherit it without
## shearing, and the fingertip ([GXDKFingertipTouch]), the finger contact and the shapes of the
## physical hand follow it. 1 = the model's hands.
@export_range(0.5, 2.0, 0.01) var body_hand_scale := 1.0:
	set(value):
		body_hand_scale = value
		_apply_hand_scale()
## Scales the avatar so its eyes are at the player's eye height.
@export var match_eye_height := true
## The player's eye height (m). 0 = the one GXDK forces or the highest measured in game.
@export var player_eye_height := 0.0
## Head turn relative to the torso from which the torso follows it.
@export_range(0.0, 90.0, 1.0, "radians_as_degrees") var torso_turn_threshold := deg_to_rad(40.0)
## How fast the torso recentres towards the head within the threshold (1/s).
@export var torso_recenter_speed := 0.6
## Hides the avatar's head so it does not block the view: its triangles go to a separate mesh
## that is not drawn ([GXDKHeadMeshSplitter], KIT-13). The bone is not scaled.
@export var hide_head := true
## Also hides the neck (cut flush with the shoulders): from the eyes it could be
## seen from inside when looking down.
@export var hide_neck := true
## Average weight on the head (and neck) bones from which a triangle is hidden (0..1).
## Less takes more skin of the neck and shoulders.
@export_range(0.05, 1.0, 0.05) var head_cut_weight := 0.5
## Layers of the floor the body stands on.
@export_flags_3d_physics var floor_mask := 1
## Standing, seated or automatic. In [code]AUTO[/code] it sits down when the eyes stay for
## [member seated_detect_time] between [member seated_min_ratio] and [member seated_eye_ratio] of
## the standing height ([member player_eye_height], GXDK's or the highest measured), and stands
## up when leaving that band. Seat and legs: "Seated" group of [GXDKFullBodyModifier3D].
@export var posture := Posture.STANDING
## AUTO: below this fraction of the standing eye height, seated.
@export_range(0.5, 1.0, 0.01) var seated_eye_ratio := 0.85
## AUTO: below this fraction, crouched (not seated).
@export_range(0.2, 0.9, 0.01) var seated_min_ratio := 0.55
## AUTO: time with the head at seated height before sitting down (s); avoids sitting when
## crouching for a moment.
@export var seated_detect_time := 1.5
## Seated, the seat stays fixed until the head moves further than this from it horizontally
## (m): leaning does not move the chair.
@export var seat_recenter_distance := 0.45
#endregion


#region Private variables
var _camera: Node3D
var _hands: Array[Node3D] = [null, null]
# Floor ray of _floor_below(), its reused result and the RIDs its exclude was built from (body,
# left and right hand; empty = none).
var _floor_ray := PhysicsRayQueryParameters3D.new()
var _floor_hit := PhysicsIntersectRayResult3D.new()
var _floor_rids: Array[RID] = [RID(), RID(), RID()]
var _model: Node3D
var _skeleton: Skeleton3D
var _body_mod: GXDKFullBodyModifier3D
var _head_meshes: Array[GeometryInstance3D] = []
var _shadow_settings := {}        # geometry -> the model's original cast_shadow
var _arms_mod: GXDKArmsModifier3D
var _active_mode := Mode.GXDK_HANDS
var _hand_skin: GXDKHandSkin      # the hand skin the model was built with
var _model_angle := 0.0           # yaw of the model's forward in its space
var _model_shoulders := Vector3(0.0, 1.18, 0.0)
var _model_eyes := 1.45           # model's eye height at rest (m, model space)
var _yaw := 0.0
var _yaw_started := false
var _arms_torso := Basis()        # IK_ARMS torso in the world, from the last _place()
var _auto_height := 0.0
var _scale := 1.0
var _arms_scale := 1.0            # arms_scale or the one from player_arm_length
var _hands_scale := 1.0           # scale of the arms model (the hands')
var _lengthen := 1.0              # _arms_scale / _hands_scale: upper arm and forearm lengthening
var _scale_started := false
var _seated := false
var _seated_time := 0.0
var _seat_anchor := Vector3()
var _seat_anchored := false
var _rebuild_pending := false
var _hand_missing := false        # a hand path finds nothing yet: looked for every frame
var _model_problem := ""          # why the model of the chosen mode cannot be used
var _bones := {}                  # roles of the current model (GXDKBoneProfile)
var _meter := 1.0                 # one model metre in skeleton space
# Per side: PackedVector2Array (t from the wrist 0 to the elbow 1, radius in model m); empty =
# not measured.
var _forearm_radii: Array = []
# Read every frame (GXDKAvatarMeasure): set on entering the tree; the handler, on sibling change.
var _frame_node: Node3D
var _collision_parent: CollisionObject3D
var _eye_handler: GXDKPhysicalMovementHandler
var _eye_handler_found := false
#endregion


#region Public functions
## Active model (null in [code]GXDK_HANDS[/code]).
func get_model() -> Node3D:
	return _model


## Skeleton of the active model (null in [code]GXDK_HANDS[/code]).
func get_skeleton() -> Skeleton3D:
	return _skeleton


## Bones of the active model (role -> index, [method GXDKBoneProfile.resolve]); empty in
## [code]GXDK_HANDS[/code].
func get_bones() -> Dictionary:
	return _bones


## The mode that really applies (without a model, [code]GXDK_HANDS[/code]).
func get_active_mode() -> Mode:
	return _active_mode


## The hand profile of the active model ([member arms_hand_profile] or
## [member body_hand_profile]); null in [code]GXDK_HANDS[/code] or if it has none.
func get_hand_profile() -> GXDKHandProfile:
	if _active_mode == Mode.IK_ARMS:
		return arms_hand_profile
	if _active_mode == Mode.FULL_BODY:
		return body_hand_profile
	return null


## Short gesture of the avatar's hand ([param side]: 0 left, 1 right):
## [code]&"recoil"[/code] (recoil with the open palm; [param strength] 0..1) or
## [code]&"press"[/code] (open palm pressed). Without arms it does nothing.
func gesture(side: int, type: StringName, strength := 0.0) -> void:
	if _arms_mod != null and is_instance_valid(_arms_mod):
		_arms_mod.gesture(side, type, strength)


## Scale of the arms' length in [code]IK_ARMS[/code] (the calibrated one if there is
## [member player_arm_length]).
func get_arms_scale() -> float:
	return _arms_scale


## Forearm frame [param side] (0 left, 1 right) in the world, or null without arms: origin at the
## wrist, -Z from the elbow towards the wrist and +Y towards the back of the hand, following the
## forearm's twist. Used to mount pieces on the bracer.
func get_forearm_frame(side: int) -> Variant:
	if _arms_mod == null or not is_instance_valid(_arms_mod) or _skeleton == null:
		return null
	var m: Variant = _arms_mod.get_forearm_frame(side)
	if m == null:
		return null
	var g := _skeleton.global_transform * (m as Transform3D)
	return Transform3D(g.basis.orthonormalized(), g.origin)


## Frame of the avatar's palm [param side] (0 left, 1 right) in the world, or null without arms:
## origin at the palm's centre, Y towards the fingers and X towards the index, like
## [method GXDKAvatarCollisionHand.get_palm_frame], but with the avatar's gestures (the recoil).
## Used to mount pieces that wrap the hand.
func get_hand_frame(side: int) -> Variant:
	if _arms_mod == null or not is_instance_valid(_arms_mod) or _skeleton == null:
		return null
	var m: Variant = _arms_mod.get_hand_frame(side)
	if m == null:
		return null
	var g := _skeleton.global_transform * (m as Transform3D)
	return Transform3D(g.basis.orthonormalized(), g.origin)


## Tip of the avatar's finger [param finger] (0 thumb, 1 index, 2 middle, 3 ring, 4 little) of
## side [param side] (0 left, 1 right) in the world, or null without arms or without that finger:
## the visible fingertip after the IK and the fingers, origin at the tip and the basis of its last
## phalanx (the model's axes). Read it in the skeleton's [signal Skeleton3D.skeleton_updated]
## ([method get_skeleton]) to have this frame's pose. [GXDKFingertipTouch] follows the index.
func get_fingertip(side: int, finger := 1) -> Variant:
	if _arms_mod == null or not is_instance_valid(_arms_mod) or _skeleton == null:
		return null
	var m: Variant = _arms_mod.get_fingertip(side, finger)
	if m == null:
		return null
	return _skeleton.global_transform * (m as Transform3D)


## Elbow [param side] (0 left, 1 right) in the world, from the last IK, or null without arms.
## With [method get_forearm_frame] it gives the elbow→wrist segment ([GXDKForearmCollision]).
func get_elbow(side: int) -> Variant:
	if _arms_mod == null or not is_instance_valid(_arms_mod) or _skeleton == null:
		return null
	var c: Variant = _arms_mod.get_elbow(side)
	if c == null:
		return null
	return _skeleton.global_transform * (c as Vector3)


## Thickness of the avatar's forearm [param side] (0 left, 1 right), in world m: the radius
## around the elbow→wrist axis that does not exceed the fraction [param percentile] of the
## forearm's vertices between the wrist and [param up_to] (0 the wrist, 1 the elbow). Measured
## once in the rest pose, with the vertices whose heaviest bone is the forearm (or one of its
## bones that is not the hand); lengthening the arm does not change the radius. 0 without arms
## or without a skinned mesh. Used so a piece that wraps the forearm covers it all.
func get_forearm_radius(side: int, up_to := 1.0, percentile := 0.9) -> float:
	if _skeleton == null or not is_instance_valid(_skeleton) or side < 0 or side > 1:
		return 0.0
	if _forearm_radii.is_empty():
		for suffix in ["_l", "_r"]:
			_forearm_radii.append(GXDKAvatarMeasure.forearm_points(_skeleton, _model, _bones,
				suffix, _meter))
	var radii: Array[float] = []
	for v in (_forearm_radii[side] as PackedVector2Array):
		if v.x >= 0.0 and v.x <= up_to:
			radii.append(v.y)
	if radii.is_empty():
		return 0.0
	radii.sort()
	return radii[clampi(int(radii.size() * percentile), 0, radii.size() - 1)] * get_model_scale()


## Scale the model is seen with in the world (in [code]IK_ARMS[/code] the hands'; in
## [code]FULL_BODY[/code] the one that fits it to the player's height).
func get_model_scale() -> float:
	if _active_mode == Mode.IK_ARMS:
		return _hands_scale
	if _active_mode == Mode.FULL_BODY:
		return _scale
	return 1.0


## Geometries of the hidden head in [code]FULL_BODY[/code] with [member hide_head] (empty if
## none): neither the XR camera nor any other camera draws them.
func get_head_meshes() -> Array[GeometryInstance3D]:
	return _head_meshes.duplicate()


## True if the full body is seated ([member posture]).
func is_seated() -> bool:
	return _seated and _active_mode == Mode.FULL_BODY


## Scale of the arms model in [code]IK_ARMS[/code] (the hands'); the rest up to
## [method get_arms_scale] is upper arm and forearm lengthening.
func get_hands_scale() -> float:
	return _hands_scale


## The hand scale that applies to the active mode: [member body_hand_scale] in
## [code]FULL_BODY[/code], [member arms_hand_scale] in [code]IK_ARMS[/code], 1 with the GXDK
## hands. It is on top of [method get_model_scale].
func get_hand_scale() -> float:
	if _active_mode == Mode.IK_ARMS:
		return arms_hand_scale
	if _active_mode == Mode.FULL_BODY:
		return body_hand_scale
	return 1.0
#endregion


#region Private functions
func _enter_tree() -> void:
	add_to_group(AVATAR_GROUP)
	var nodes := GXDKAvatarMeasure.player_nodes(self)
	_frame_node = nodes[0]
	_collision_parent = nodes[1]
	_eye_handler_found = false
	get_parent().child_order_changed.connect(_on_siblings_changed)
	_rebuild_other_avatars()
	# Back in the tree: the hands showed themselves when it left.
	if is_node_ready():
		_request_rebuild()


func _exit_tree() -> void:
	get_parent().child_order_changed.disconnect(_on_siblings_changed)
	# Nothing draws the hands in their place any more.
	_draw_hands(false)
	for h in _hands:
		if is_instance_valid(h) and h is GXDKAvatarCollisionHand:
			(h as GXDKAvatarCollisionHand).model_profile = null
	_rebuild_other_avatars()


func _ready() -> void:
	_request_rebuild()


func _process(delta: float) -> void:
	_forget_freed_hands()
	if Engine.is_editor_hint():
		# A hand whose script reloads forgets who draws it and builds its mesh again.
		_draw_hands(_active_mode != Mode.GXDK_HANDS)
	if _hand_missing and _hand_arrived():
		_request_rebuild()
	if _model and _camera:
		_place(delta)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if mode == Mode.IK_ARMS and arms_scene == null:
		warnings.append("IK_ARMS needs a model in arms_scene: without one the GXDK hands are drawn.")
	if mode == Mode.FULL_BODY and body_scene == null:
		warnings.append("FULL_BODY needs a model in body_scene: without one the GXDK hands are drawn.")
	if _model_problem != "":
		warnings.append(_model_problem)
	if not is_inside_tree():
		return warnings
	if get_node_or_null(camera_path) == null:
		warnings.append("camera_path finds no node: the arms and the body follow the XR camera.")
	var hands: Array[Node] = [get_node_or_null(left_hand_path), get_node_or_null(right_hand_path)]
	var paths := ["left_hand_path", "right_hand_path"]
	var plain := false
	for s in 2:
		if hands[s] == null:
			warnings.append("%s finds no node: it must be the %s GXDKCollisionHand." % [paths[s],
				"left" if s == 0 else "right"])
		elif not hands[s] is GXDKCollisionHand:
			warnings.append("%s must be a GXDKCollisionHand (%s is a %s): the avatar cannot hide it."
				% [paths[s], hands[s].name, hands[s].get_class()])
		else:
			if (hands[s] as GXDKCollisionHand).hand != s:
				warnings.append("%s points to a hand set to the other side (its 'hand' property)."
					% paths[s])
			plain = plain or not hands[s] is GXDKAvatarCollisionHand
	if hands[0] != null and hands[0] == hands[1]:
		warnings.append("left_hand_path and right_hand_path point to the same hand.")
	if plain and mode != Mode.GXDK_HANDS:
		warnings.append("With arms or a body the hands should be GXDKAvatarCollisionHand: on a "
			+ "plain GXDKCollisionHand the model follows the hand, but its fingers do not collide "
			+ "and there are no controller fingers, hand profile or hand tracking palm.")
	var other := _avatar_before()
	if other != null:
		warnings.append("another GXDKPlayerAvatar (%s) already draws these hands: this one draws "
			% get_path_to(other) + "nothing. Keep one avatar per player and choose with its mode.")
	return warnings


func _request_rebuild() -> void:
	if not is_inside_tree() or _rebuild_pending:
		return
	_rebuild_pending = true
	# Deferred: the GXDK hands create their skeleton in their _ready.
	_rebuild.call_deferred()


func _rebuild() -> void:
	_rebuild_pending = false
	if not is_inside_tree():
		return
	# Every model built before, not only _model: after a script reload it is null but the model
	# is still a child.
	for child in get_children():
		if child.has_meta(MODEL_META):
			remove_child(child)
			child.queue_free()
	_model = null
	_skeleton = null
	_hand_skin = null
	_body_mod = null
	_arms_mod = null
	_head_meshes = []
	_shadow_settings = {}
	_yaw_started = false
	_scale_started = false
	_arms_scale = arms_scale
	_hands_scale = arms_scale
	_lengthen = 1.0
	_bones = {}
	_forearm_radii = []
	_camera = get_node_or_null(camera_path)
	_model_problem = ""
	_resolve_hands()

	_active_mode = mode
	var scene: PackedScene = arms_scene if mode == Mode.IK_ARMS \
		else (body_scene if mode == Mode.FULL_BODY else null)
	if _avatar_before() != null:
		# One avatar per pair of hands: the first in the tree draws them (KIT-41).
		push_warning("GXDKPlayerAvatar: %s draws nothing, another avatar already draws its hands"
			% get_path())
		_hands = [null, null]
		_hand_missing = false
		_active_mode = Mode.GXDK_HANDS
	elif mode != Mode.GXDK_HANDS and not scene:
		push_warning("GXDKPlayerAvatar: missing the model for %s; using the GXDK hands"
			% Mode.keys()[mode])
		_active_mode = Mode.GXDK_HANDS
	# One representation (KIT-41): the hands draw themselves only in GXDK_HANDS, in the editor
	# as in game, without writing anything they save in the scene.
	_draw_hands(_active_mode != Mode.GXDK_HANDS)
	_apply_hand_profile()
	update_configuration_warnings()
	if _active_mode == Mode.GXDK_HANDS:
		mode_changed.emit(_active_mode)
		return

	_model = scene.instantiate()
	_model.set_meta(MODEL_META, true)
	add_child(_model)
	_skeleton = GXDKAvatarMeasure.find_skeleton(_model)
	if not _skeleton:
		# A model that cannot follow the hands is not a representation: the GXDK hands stay.
		_model_problem = "%s has no Skeleton3D: the GXDK hands are drawn." % (
			"arms_scene" if mode == Mode.IK_ARMS else "body_scene")
		push_error("GXDKPlayerAvatar: the model has no Skeleton3D; using the GXDK hands")
		remove_child(_model)
		_model.queue_free()
		_model = null
		_active_mode = Mode.GXDK_HANDS
		_draw_hands(false)
		_apply_hand_profile()
		update_configuration_warnings()
		mode_changed.emit(_active_mode)
		return
	# Before anything reads or splits the meshes: the hands' own skin weights, if the profile
	# has them (in the editor too, which shows what the game does).
	_hand_skin = _profile_hand_skin()
	if _hand_skin:
		_hand_skin.apply(_skeleton)
	var bones := bone_profile.resolve(_skeleton) if bone_profile \
		else GXDKBoneProfile.detect(_skeleton)
	# From skeleton space to model space (the skeleton may come rotated or scaled).
	var rel := GXDKAvatarMeasure.relative(_model, _skeleton)
	var meter := 1.0 / maxf(rel.basis.get_scale().x, 1e-6)
	_bones = bones
	_meter = meter
	var rest := func(role: String) -> Vector3:
		return rel * _skeleton.get_bone_global_rest(bones[role]).origin
	var forward := model_forward
	if forward == Vector3.ZERO:
		forward = Vector3.BACK
		if bones.has("foot_l") and bones.has("toes_l"):
			var f: Vector3 = rest.call("toes_l") - rest.call("foot_l")
			f.y = 0.0
			if f.length_squared() > 1e-6:
				forward = f
	forward.y = 0.0
	forward = forward.normalized()
	_model_angle = atan2(forward.x, forward.z)
	if bones.has("upper_arm_l") and bones.has("upper_arm_r"):
		_model_shoulders = (rest.call("upper_arm_l") + rest.call("upper_arm_r")) * 0.5
	if player_arm_length > 0.0 and scale_by_arm_length:
		var model_length := GXDKAvatarMeasure.arm_length(_skeleton, bones) / meter
		if model_length > 0.0:
			_arms_scale = clampf(player_arm_length / model_length, 0.5, 2.0)
	_hands_scale = _arms_scale
	if _active_mode == Mode.IK_ARMS:
		_split_scale(bones, meter)
	var to_skeleton := rel.basis.inverse()
	var forward_s := (to_skeleton * forward).normalized()
	var up_s := (to_skeleton * Vector3.UP).normalized()

	if _active_mode == Mode.FULL_BODY:
		_body_mod = GXDKFullBodyModifier3D.new()
		_body_mod.name = "GXDKFullBodyModifier3D"
		_body_mod.floor_mask = floor_mask
		_body_mod.camera = _camera
		_body_mod.seated = _seated
		_seat_anchored = false
		_body_mod.exclude = _excluded_rids()
		_body_mod.configure(_skeleton, bones, forward_s, up_s, meter)
		_model_eyes = _body_mod.rest_eye_height(_skeleton) / meter
	if Engine.is_editor_hint():
		if _body_mod:
			_body_mod.free()
			_body_mod = null
		_apply_shadows()
		_place(0.0)
		return
	if _body_mod:
		_skeleton.add_child(_body_mod)
		if hide_head:
			_hide_head(bones)

	var references: Array[Transform3D] = [Transform3D(), Transform3D()]
	for s in 2:
		var h := _hands[s]
		if h is GXDKAvatarCollisionHand:
			references[s] = (h as GXDKAvatarCollisionHand).get_palm_frame()
		else:
			var hand_scene: PackedScene = h.alternative_hand_scene \
				if h and "alternative_hand_scene" in h and h.alternative_hand_scene \
				else load(GXDK_HAND_SCENES[s])
			references[s] = GXDKAvatarCollisionHand.palm_frame_from_scene(hand_scene, s)
	_arms_mod = GXDKArmsModifier3D.new()
	_arms_mod.name = "GXDKArmsModifier3D"
	_arms_mod.hands = _hands
	_arms_mod.lengthen = _lengthen if _active_mode == Mode.IK_ARMS else 1.0
	_arms_mod.hand_scale = get_hand_scale()
	# The IK offsets are in world metres: with scaled arms, a world metre is less skeleton
	# space.
	var arms_meter := meter / _hands_scale if _active_mode == Mode.IK_ARMS else meter
	_arms_mod.configure(_skeleton, bones, references, forward_s, up_s, arms_meter)
	_skeleton.add_child(_arms_mod)
	_apply_hand_profile()
	if _arms_mod.has_signal(&"modification_processed"):
		_arms_mod.connect(&"modification_processed", forearms_placed.emit)
	_apply_shadows()
	mode_changed.emit(_active_mode)


func _place(delta: float) -> void:
	if not _camera:
		return
	var frame := _player_frame()   # the CharacterBody3D's, also rolled or upside down (zero g)
	var cam := frame.affine_inverse() * _camera.global_transform
	var head_yaw := _yaw_of(cam.basis, Vector3.UP)
	var follow := _yaw_started and delta != 0.0
	if not follow:
		_yaw = head_yaw
		_yaw_started = true
	if _active_mode == Mode.IK_ARMS:
		if follow:   # from the last torso, kept in the world: the body turns under the head
			_yaw = lerp_angle(_yaw_of(frame.basis.inverse() * _arms_torso, Vector3.UP), head_yaw,
				1.0 - exp(-yaw_follow_speed * delta))
		var torso := frame.basis * Basis(Vector3.UP, _yaw)
		_arms_torso = torso
		var base := (torso * Basis(Vector3.UP, PI - _model_angle)).scaled(Vector3.ONE * _hands_scale)
		var shoulders := _camera.global_position \
			+ torso * Vector3(0.0, -shoulder_drop, shoulder_back)
		# The model is moved, not this node, so as not to dirty the scene in the editor.
		_model.global_transform = Transform3D(base, shoulders - base * _model_shoulders)
		return

	# Full body: standing on the floor of the player's frame.
	if follow:
		var dif := angle_difference(_yaw, head_yaw)
		if absf(dif) > torso_turn_threshold:
			_yaw += dif - signf(dif) * torso_turn_threshold
		_yaw = lerp_angle(_yaw, head_yaw, 1.0 - exp(-torso_recenter_speed * delta))
	# Real floor under the camera (the GXDK body may float or sink a few cm).
	var floor_y := _floor_below(frame, cam.origin)
	if not Engine.is_editor_hint():
		if cam.origin.y - floor_y > 0.5 and not _seated:
			_auto_height = maxf(_auto_height, cam.origin.y - floor_y)
		_update_posture(cam.origin.y - floor_y, delta)
	if match_eye_height and not Engine.is_editor_hint():
		var h := _standing_eye_height()
		if h > 0.0 and _model_eyes > 0.0:
			var target := clampf(h / _model_eyes, 0.8, 1.3)
			_scale = target if not _scale_started \
				else lerpf(_scale, target, 1.0 - exp(-2.0 * delta))
			_scale_started = true
	var torso := Basis(Vector3.UP, _yaw)
	var base := (torso * Basis(Vector3.UP, PI - _model_angle)).scaled(Vector3.ONE * _scale)
	var pos := Vector3(cam.origin.x, floor_y, cam.origin.z) \
		- torso * Vector3(0.0, 0.0, -0.1 * _scale)
	if _seated:
		# The seat does not move when leaning: only if the head goes far. It is stored in the
		# XROrigin3D's space, because GXDK moves the player's body under the head.
		var to_origin := _origin_frame().affine_inverse() * frame
		var here := to_origin * pos
		if not _seat_anchored or Vector2(here.x - _seat_anchor.x, here.z - _seat_anchor.z) \
				.length() > seat_recenter_distance:
			_seat_anchor = here
			_seat_anchored = true
		var seat := to_origin.affine_inverse() * _seat_anchor
		pos = Vector3(seat.x, floor_y, seat.z)
	_model.global_transform = frame * Transform3D(base, pos)


## The parent's frame (the XROrigin3D) in the world.
func _origin_frame() -> Transform3D:
	var p := get_parent() as Node3D
	return p.global_transform.orthonormalized() if p else Transform3D()


## The player's standing eye height (m): [member player_eye_height], the one GXDK forces or the
## highest measured standing (0 if unknown).
func _standing_eye_height() -> float:
	if player_eye_height > 0.0:
		return player_eye_height
	var h := _gxdk_eye_height()
	return h if h > 0.0 else _auto_height


## Decides whether the body is seated ([member posture]) with the eyes [param eye] m above the
## floor.
func _update_posture(eye: float, delta: float) -> void:
	var want := false
	if posture == Posture.SEATED:
		want = true
	elif posture == Posture.AUTO:
		var standing := _standing_eye_height()
		var r := eye / standing if standing > 0.0 else 1.0
		if _seated:
			# With a margin, so as not to stand up and sit down at the edge.
			want = r < seated_eye_ratio + 0.05 and r > seated_min_ratio - 0.05
		else:
			var low := r < seated_eye_ratio and r > seated_min_ratio
			_seated_time = _seated_time + delta if low else 0.0
			want = _seated_time >= seated_detect_time
	if want == _seated:
		return
	_seated = want
	_seated_time = 0.0
	_seat_anchored = false
	if _body_mod != null and is_instance_valid(_body_mod):
		_body_mod.seated = want
	seated_changed.emit(want)


## Splits the model's head (and neck) into separate meshes and turns them off (KIT-13).
func _hide_head(bones: Dictionary) -> void:
	var hidden := GXDKHeadMeshSplitter.head_bones(_skeleton, bones, hide_neck)
	_head_meshes = GXDKHeadMeshSplitter.split(_model, _skeleton, hidden, head_cut_weight)
	if _head_meshes.is_empty():
		push_warning("GXDKPlayerAvatar: no head mesh to hide in %s"
			% body_scene.resource_path)


## The model's shadows according to [member cast_shadows]. The hidden head is never drawn:
## without shadows it is turned off and with shadows it stays only for the shadow pass (KIT-13).
func _apply_shadows() -> void:
	for n in _model.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not _shadow_settings.has(g):
			_shadow_settings[g] = g.cast_shadow
		var original: int = _shadow_settings[g]
		var casts := cast_shadows and original != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if _head_meshes.has(g):
			g.visible = casts
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if casts \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			g.cast_shadow = original as GeometryInstance3D.ShadowCastingSetting if cast_shadows \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Splits [code]_arms_scale[/code] between the model's scale (which sets the hands' size) and a
## lengthening along the upper arm and forearm, so big hands in the model, or a long calibrated
## arm, do not leave giant hands.
func _split_scale(bones: Dictionary, meter: float) -> void:
	if hand_ratio <= 0.0 and player_hand_length <= 0.0:
		return
	var model_hand := GXDKAvatarMeasure.hand_length(_skeleton, bones) / meter
	var model_arm := GXDKAvatarMeasure.arm_length(_skeleton, bones) / meter
	if model_hand <= 0.0 or model_arm <= 0.0:
		return
	var target := player_hand_length
	if target <= 0.0:
		target = model_arm * _arms_scale * hand_ratio
	_hands_scale = clampf(target / model_hand, _arms_scale / maxf(max_arm_lengthen, 1.0),
		_arms_scale)
	_lengthen = _arms_scale / _hands_scale


## Yaw of a basis (where -Z faces) around [param up], as an angle of
## [code]Basis(UP, a)[/code].
func _yaw_of(b: Basis, up: Vector3) -> float:
	var f := -b.z
	f -= up * up.dot(f)
	if f.length_squared() < 1e-6:
		f = b.y if b.y.dot(up) < 0.0 else -b.y   # facing up or down: the crown is used
		f -= up * up.dot(f)
	return atan2(-f.x, -f.z)


## Eye height [GXDKPhysicalMovementHandler] forces (0 if it leaves the physical height).
func _gxdk_eye_height() -> float:
	if not _eye_handler_found and get_parent():
		_eye_handler_found = true
		_eye_handler = GXDKAvatarMeasure.movement_handler(get_parent())
	return maxf(_eye_handler.player_target_eye_height, 0.0) if is_instance_valid(_eye_handler) \
		else 0.0


func _on_siblings_changed() -> void:
	_eye_handler_found = false


## Floor height under [param cam_local] in the player's frame (0 if there is no floor nearby).
func _floor_below(frame: Transform3D, cam_local: Vector3) -> float:
	if Engine.is_editor_hint() or not is_inside_tree():
		return 0.0
	_floor_ray.from = frame * cam_local
	_floor_ray.to = frame * Vector3(cam_local.x, -0.6, cam_local.z)
	_floor_ray.collision_mask = floor_mask
	_update_floor_exclude()
	if not get_world_3d().direct_space_state.intersect_ray_into(_floor_ray, _floor_hit):
		return 0.0
	return (frame.affine_inverse() * _floor_hit.position).y


# Gives the floor ray _excluded_rids() only when one changes (setting exclude rebuilds the set).
func _update_floor_exclude() -> void:
	var body := _hand_rid(_collision_parent)
	var left := _hand_rid(_hands[0])
	var right := _hand_rid(_hands[1])
	if body == _floor_rids[0] and left == _floor_rids[1] and right == _floor_rids[2]:
		return
	_floor_rids = [body, left, right]
	_floor_ray.exclude = _excluded_rids()


static func _hand_rid(h: Variant) -> RID:
	return (h as CollisionObject3D).get_rid() if is_instance_valid(h) and h is CollisionObject3D \
		else RID()


func _player_frame() -> Transform3D:
	return _frame_node.global_transform.orthonormalized() if is_instance_valid(_frame_node) \
		else Transform3D()


func _excluded_rids() -> Array[RID]:
	var rids: Array[RID] = []
	if is_instance_valid(_collision_parent):
		rids.append(_collision_parent.get_rid())
	for h in _hands:
		if is_instance_valid(h) and h is CollisionObject3D:
			rids.append((h as CollisionObject3D).get_rid())
	return rids


# The active model's hand profile goes to the hands (their controller fingers) and to the arms
# (the roll); null in GXDK_HANDS.
func _apply_hand_profile() -> void:
	if Engine.is_editor_hint():
		return
	var profile := get_hand_profile()
	var palm_scale := get_hand_scale() if _arms_mod != null and is_instance_valid(_arms_mod) \
		else 1.0
	for h in _hands:
		if is_instance_valid(h) and h is GXDKAvatarCollisionHand:
			(h as GXDKAvatarCollisionHand).model_profile = profile
			(h as GXDKAvatarCollisionHand).palm_scale = palm_scale
	if _arms_mod != null and is_instance_valid(_arms_mod):
		_arms_mod.hand_profile = profile


# A new hand scale reaches the arms and the hands without building the model again.
func _apply_hand_scale() -> void:
	if _arms_mod != null and is_instance_valid(_arms_mod):
		_arms_mod.hand_scale = get_hand_scale()
	_apply_hand_profile()


# Who draws the hands (KIT-41): this avatar's model ([param by_avatar]) or the hands themselves.
# In game a GXDKAvatarCollisionHand is also told, so it takes the avatar's shapes; in the editor
# only its mesh is hidden, so the scene saves nothing. Safe to call every frame.
func _draw_hands(by_avatar: bool) -> void:
	for h in _hands:
		if is_instance_valid(h):
			_draw_hand(h, by_avatar)


func _draw_hand(h: Node3D, by_avatar: bool) -> void:
	if not is_instance_valid(h) or not h is GXDKCollisionHand:
		return
	if h is GXDKAvatarCollisionHand and not Engine.is_editor_hint():
		(h as GXDKAvatarCollisionHand).external_representation = by_avatar
	var hand := h as GXDKCollisionHand
	if hand.is_visuals_hidden_by(self) != by_avatar:
		hand.set_visuals_hidden_by(self, by_avatar)


# Takes the hands at the paths. One that is no longer this avatar's draws itself again, and one
# that leaves the tree (the rig swaps it) has the avatar built again.
func _resolve_hands() -> void:
	var hands: Array[Node3D] = [get_node_or_null(left_hand_path) as Node3D,
		get_node_or_null(right_hand_path) as Node3D]
	for h in _hands:
		if is_instance_valid(h) and not hands.has(h):
			_draw_hand(h, false)
	_hands = hands
	_hand_missing = false
	for s in 2:
		var h := _hands[s]
		if h == null:
			_hand_missing = _hand_missing \
				or not (left_hand_path if s == 0 else right_hand_path).is_empty()
		elif not h.tree_exited.is_connected(_request_rebuild):
			h.tree_exited.connect(_request_rebuild)


# A hand freed in game: its tree_exited asked for a rebuild, but with free() the avatar and its
# arms would still use it (and its RID) until then. Forget it now; a hand that comes back at the
# path has the avatar built again (_hand_arrived()).
func _forget_freed_hands() -> void:
	var forgot := false
	for s in 2:
		var h: Variant = _hands[s]
		if typeof(h) == TYPE_OBJECT and not is_instance_valid(h):
			_hands[s] = null
			forgot = true
	if not forgot:
		return
	_hand_missing = true
	if _arms_mod != null and is_instance_valid(_arms_mod):
		_arms_mod.hands = _hands


# true when a hand path that found nothing finds a node now.
func _hand_arrived() -> bool:
	return (_hands[0] == null and has_node(left_hand_path)) \
		or (_hands[1] == null and has_node(right_hand_path))


# Another avatar, earlier in the tree, on one of this avatar's hands (null if none).
func _avatar_before() -> GXDKPlayerAvatar:
	if not is_inside_tree():
		return null
	var mine := [get_node_or_null(left_hand_path), get_node_or_null(right_hand_path)]
	for n in get_tree().get_nodes_in_group(AVATAR_GROUP):
		var other := n as GXDKPlayerAvatar
		if other == null or other == self or other.is_greater_than(self):
			continue
		for path: NodePath in [other.left_hand_path, other.right_hand_path]:
			var h := other.get_node_or_null(path)
			if h != null and mine.has(h):
				return other
	return null


# An avatar came or left: the others decide again who draws their hands.
func _rebuild_other_avatars() -> void:
	for n in get_tree().get_nodes_in_group(AVATAR_GROUP):
		if n != self and n is GXDKPlayerAvatar:
			(n as GXDKPlayerAvatar)._request_rebuild()
			(n as GXDKPlayerAvatar).update_configuration_warnings()


# The hand skin of the active model's profile (null without one).
func _profile_hand_skin() -> GXDKHandSkin:
	var profile := get_hand_profile()
	return profile.hand_skin if profile else null


# A profile with another hand skin: the model is built again with it (the meshes may already be
# split or measured).
func _check_hand_skin() -> void:
	if _skeleton != null and _profile_hand_skin() != _hand_skin:
		_request_rebuild()
#endregion
