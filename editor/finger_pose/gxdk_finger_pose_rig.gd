#-------------------------------------------------------------------------------
# gxdk_finger_pose_rig.gd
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
extends RefCounted

## The hand the "GXDK Finger Poses" dock shows and edits, posed with the game's own code.
##
## Two kinds of hand:[br]
## - [constant GXDK]: a skeleton with the GXDK hand's bones and no arm (the kit's hand, or a
##   model with its bone names). [GXDKControllerFingersModifier3D] poses it directly
##   ([method GXDKControllerFingersModifier3D.pose_fingers]).[br]
## - [constant AVATAR]: a humanoid with arms ([GXDKBoneProfile]), as [GXDKPlayerAvatar] shows it.
##   As in game, a hidden GXDK hand per side is posed by [GXDKControllerFingersModifier3D] and
##   [GXDKArmsModifier3D] copies it onto the model, with the profile's copy from rest, roll and
##   the pose's thumb twist ([method GXDKArmsModifier3D.copy_fingers]).[br]
## The poses come from [member profile]. [method evaluate] poses a skeleton for some finger
## closures; the dock calls it from a preview modifier on the shown skeleton (nothing is saved in
## the scene: the modifiers' poses are not stored) and, for trials (handles, the check), on a
## copy of the skeleton that is never shown. It has no [code]class_name[/code]: it only exists in
## the editor and in the tests.


#region Constants
const GXDK := 0
const AVATAR := 1
const FINGERS: Array = GXDKControllerFingersModifier3D.FINGERS
## The GXDK hand's chain of each finger, from the base to the tip (without "Left"/"Right").
const GXDK_CHAINS := GXDKArmsModifier3D.GXDK_FINGERS
## How deep (in finger radii) a phalanx may go into the palm's box before [method check] flags
## it: the shapes are those of the game's collisions, fuller than the skin, and in the kit's fist
## the GXDK hand's tips reach 1.4 radii.
const PALM_TOLERANCE := 1.75
## How much (in finger radii) the thumb may go into a finger: in a fist it lies on the index
## (1.1 radii in the kit's).
const THUMB_TOLERANCE := 1.25
## How much two fingers may go into each other: side by side they only touch.
const FINGER_TOLERANCE := 0.5
## The final poses the dock edits. Each one is what the game shows in one controller state, and
## is a slice of one of the profile's poses: the [code]fingers[/code] (indices in
## [constant FINGERS]) of [code]pose[/code]. It is seen with the controller's [code]inputs[/code]
## (trigger, grip, index on the trigger, thumb on the controller and thumb away from it, as
## [method GXDKControllerFingersModifier3D.compute_closures] takes them), with every finger at
## [code]closure[/code] or with the grab pose at [code]held[/code]. Final poses that share a
## pose and a finger share its values (the closed index is that of both the fist and the pressed
## trigger). In the final poses of [constant GXDKControllerFingersModifier3D.STATES] (same names)
## the other fingers can be set apart ([member GXDKHandProfile.state_poses]); "Hand at rest",
## "Hand closed (fist)" and "Holding" have all five, and "Thumb at rest" is the same controller
## state as "Hand at rest".
const FINAL_POSES: Array = [
	{"name": "rest", "label": "Hand at rest", "pose": "relaxed",
		"fingers": [0, 1, 2, 3, 4], "inputs": [0.0, 0.0, 0.0, 0.0]},
	{"name": "fist", "label": "Hand closed (fist)", "pose": "closed",
		"fingers": [0, 1, 2, 3, 4], "closure": 1.0},
	{"name": "trigger_touch", "label": "Index on the trigger (touching)", "pose": "controller",
		"fingers": [1], "inputs": [0.0, 0.0, 1.0, 0.0]},
	{"name": "trigger_pressed", "label": "Trigger fully pressed", "pose": "closed",
		"fingers": [1], "inputs": [1.0, 0.0, 1.0, 0.0]},
	{"name": "grip_touch", "label": "Fingers on the grip (half pressed)", "pose": "controller",
		"fingers": [2, 3, 4], "inputs": [0.0, 0.5, 0.0, 0.0]},
	{"name": "grip_pressed", "label": "Grip fully pressed", "pose": "closed",
		"fingers": [2, 3, 4], "inputs": [0.0, 1.0, 0.0, 0.0]},
	{"name": "thumb_rest", "label": "Thumb at rest", "pose": "relaxed",
		"fingers": [0], "inputs": [0.0, 0.0, 0.0, 0.0]},
	{"name": "thumb_buttons", "label": "Thumb on the buttons / stick", "pose": "controller",
		"fingers": [0], "inputs": [0.0, 0.0, 0.0, 1.0]},
	{"name": "holding", "label": "Holding something (grab)", "pose": "grab",
		"fingers": [0, 1, 2, 3, 4], "held": 1.0},
	{"name": "thumb_up", "label": "Thumb up (grip pressed, thumb off)", "pose": "thumb_up",
		"fingers": [0], "inputs": [0.0, 1.0, 0.0, 0.0, 1.0]},
]
## Below this rest offset of the thumb's base and of the other fingers' (degrees,
## [method GXDKArmsModifier3D.get_rest_offset]) the proposal copies them by direction; from it to
## [constant REST_RELATIVE_FULL] more and more from their rest. The fingers' is larger: copied by
## direction they close into the fist as the GXDK ones, and a modest offset (a model whose little
## finger rests spread) does not drag their skin.
const REST_RELATIVE_START := Vector2(10.0, 20.0)
## From this rest offset (degrees; thumb, other fingers) the proposal copies them from their rest
## only.
const REST_RELATIVE_FULL := Vector2(25.0, 35.0)
#endregion


#region Public variables
## [constant GXDK] or [constant AVATAR].
var kind := GXDK
## Poses and roll in use; the dock edits it.
var profile: GXDKHandProfile
## The modifier whose code poses the GXDK fingers (not in the tree). Its weights
## ([member GXDKControllerFingersModifier3D.thumb_closure]…) give the controller states.
var controller: GXDKControllerFingersModifier3D
## Avatar only: the modifier whose code copies the fingers onto the model (not in the tree).
var arms: GXDKArmsModifier3D
#endregion


#region Private variables
var _skeletons: Array[Skeleton3D] = [null, null]   # shown skeleton of each side
var _scratch: Array[Skeleton3D] = [null, null]     # never shown copies, for trials
var _gxdk: Array[Skeleton3D] = [null, null]        # avatar: the GXDK hands copied from
# Hidden node (internal child of a shown skeleton) holding the copies: a skeleton refreshes its
# global poses when a bone changes only while it is in the tree.
var _holder: Node3D
var _start := [{}, {}]                             # avatar, per side: finger bone -> own rotation
var _bones := {}                                   # avatar: role -> bone
#endregion


#region Public functions
## Which kind of hand [param skel] is for side [param side] ([constant GXDK] or
## [constant AVATAR]), or -1 if it is neither. [param bones]: its roles
## ([method GXDKBoneProfile.resolve]; empty = detected).
static func detect(skel: Skeleton3D, side: int, bones := {}) -> int:
	if skel == null:
		return -1
	if bones.is_empty():
		bones = GXDKBoneProfile.detect(skel)
	var suffix := "_l" if side == 0 else "_r"
	if bones.has("upper_arm" + suffix) and bones.has("lower_arm" + suffix) \
			and bones.has("hand" + suffix):
		var fingers := 0
		for f: String in FINGERS:
			if bones.has(f + suffix + "1") and bones.has(f + suffix + "2"):
				fingers += 1
		return AVATAR if fingers > 0 else -1
	var prefix: String = GXDKControllerFingersModifier3D.PREFIXES[side]
	if skel.find_bone(prefix + "Hand") >= 0 and skel.find_bone(prefix + "ThumbMetacarpal") >= 0 \
			and skel.find_bone(prefix + "IndexProximal") >= 0:
		return GXDK
	return -1


## Sets it up for the GXDK hand skeletons [param left] and [param right] (either may be null).
func setup_gxdk(left: Skeleton3D, right: Skeleton3D, hand_profile: GXDKHandProfile) -> void:
	kind = GXDK
	profile = hand_profile
	_skeletons = [left, right] as Array[Skeleton3D]
	_setup()


## Sets it up for the avatar skeleton [param skel] (both sides it has). [param bones]: its roles
## (empty = detected). false if it has no arm with fingers.
func setup_avatar(skel: Skeleton3D, hand_profile: GXDKHandProfile, bones := {}) -> bool:
	if bones.is_empty():
		bones = GXDKBoneProfile.detect(skel)
	if detect(skel, 0, bones) != AVATAR and detect(skel, 1, bones) != AVATAR:
		return false
	kind = AVATAR
	profile = hand_profile
	_bones = bones
	_skeletons = [skel, skel] as Array[Skeleton3D]
	_setup()
	return true


## Frees what the rig made (the GXDK hands, the copies and the modifiers). Call it before
## dropping it.
func dispose() -> void:
	for n: Node in [controller, arms, _holder]:
		if n != null and is_instance_valid(n):
			n.free()
	controller = null
	arms = null
	_holder = null
	_gxdk = [null, null]
	_scratch = [null, null]


## The sides it can pose (0 left, 1 right).
func get_sides() -> Array[int]:
	var out: Array[int] = []
	for s in 2:
		if _skeletons[s] != null and (kind == GXDK or arms.has_side(s)):
			out.append(s)
	return out


## The shown skeleton of side [param side].
func get_skeleton(side: int) -> Skeleton3D:
	return _skeletons[side]


## true while its skeletons still exist.
func is_valid() -> bool:
	for s in 2:
		if _skeletons[s] != null and not is_instance_valid(_skeletons[s]):
			return false
	return not get_sides().is_empty()


## Poses side [param side] of [param skel] (the shown skeleton of that side or null = its
## copy for trials) with [param closures] (finger -> 0..1) and the weight [param held] of the
## grab pose, with the game's code. Returns the skeleton posed.
func evaluate(side: int, closures: Dictionary, held := 0.0, skel: Skeleton3D = null) -> Skeleton3D:
	if skel == null:
		skel = _scratch[side]
	controller.use_profile(profile)
	if kind == GXDK:
		controller.pose_fingers(skel, side, closures, held)
		return skel
	controller.pose_fingers(_gxdk[side], side, closures, held)
	# Each frame the game starts from the model's own finger pose.
	var start: Dictionary = _start[side]
	for b: int in start:
		skel.set_bone_pose_rotation(b, start[b])
	arms.hand_profile = profile
	arms.copy_fingers(skel, side, _gxdk[side], controller.get_thumb_twist())
	return skel


## Closures of every finger at [param closure] (0..1).
static func uniform(closure: float) -> Dictionary:
	var out := {}
	for f: String in FINGERS:
		out[f] = closure
	return out


## The hand of side [param side] of [param skel] as the game's collision shapes, in skeleton
## space ([method GXDKAvatarCollisionHand.shapes_from_points]): [code]palm[/code],
## [code]palm_size[/code] and [code]phalanges[/code] ([code][a, b, radius, finger, phalanx][/code],
## finger being the index in [constant FINGERS]).
func shapes(side: int, skel: Skeleton3D) -> Dictionary:
	if kind == AVATAR:
		return arms.get_hand_shapes(skel, side)
	var prefix: String = GXDKControllerFingersModifier3D.PREFIXES[side]
	var at := func(n: String) -> Vector3:
		var i := skel.find_bone(prefix + n)
		return skel.get_bone_global_pose(i).origin if i >= 0 else Vector3.INF
	var fingers := []
	var present: Array[int] = []
	for f in GXDK_CHAINS.size():
		var p: Array[Vector3] = []
		for n: String in GXDK_CHAINS[f]:
			var v: Vector3 = at.call(n)
			if v == Vector3.INF:
				break
			p.append(v)
		if p.size() == (GXDK_CHAINS[f] as Array).size():
			fingers.append(p)
			present.append(f)
	var out := GXDKAvatarCollisionHand.shapes_from_points(at.call("Hand"),
		at.call("MiddleProximal"), at.call("IndexProximal"), at.call("LittleProximal"), fingers,
		arms.finger_thickness, arms.min_finger_radius, arms.min_palm_thickness)
	for ph: Array in out["phalanges"]:
		ph[3] = present[ph[3]]
	return out


## Where the fingers of side [param side] of [param skel] meet what they should not: per problem,
## a dictionary with [code]side[/code], [code]what[/code] ([code]"palm"[/code] or
## [code]"fingers"[/code]), [code]fingers[/code] (indices in [constant FINGERS]),
## [code]phalanx[/code] (of the first finger) and [code]depth[/code] (m, beyond the tolerance's
## contact). A phalanx goes into the palm (its middle joint and tip phalanges, the thumb's tip
## one) or two phalanges of different fingers into each other (not the bases of two fingers, nor
## the thumb's metacarpal, which lie together inside the hand).
func check(side: int, skel: Skeleton3D) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var sh := shapes(side, skel)
	if sh.is_empty():
		return out
	var palm: Transform3D = sh["palm"]
	var half: Vector3 = sh["palm_size"] * 0.5
	var to_palm := palm.affine_inverse()
	var phalanges: Array = sh["phalanges"]
	for ph: Array in phalanges:
		var f: int = ph[3]
		var k: int = ph[4]
		if (f == 0 and k < 2) or (f > 0 and k < 1):
			continue
		var r: float = ph[2]
		var deepest := 0.0
		for t: float in [0.5, 0.75, 1.0]:
			var q: Vector3 = to_palm * (ph[0] as Vector3).lerp(ph[1], t)
			if absf(q.x) > half.x or absf(q.y) > half.y:
				continue
			deepest = maxf(deepest, half.z + r - absf(q.z))
		if deepest > r * PALM_TOLERANCE:
			out.append({"side": side, "what": "palm", "fingers": [f], "phalanx": k,
				"depth": deepest})
	for i in phalanges.size():
		var a: Array = phalanges[i]
		if a[3] == 0 and a[4] == 0:
			continue
		for j in range(i + 1, phalanges.size()):
			var b: Array = phalanges[j]
			if b[3] == a[3] or (b[3] == 0 and b[4] == 0) or (a[4] == 0 and b[4] == 0):
				continue
			var c := Geometry3D.get_closest_points_between_segments(a[0], a[1], b[0], b[1])
			var overlap: float = (a[2] as float) + (b[2] as float) - c[0].distance_to(c[1])
			var tolerance := THUMB_TOLERANCE if a[3] == 0 or b[3] == 0 else FINGER_TOLERANCE
			if overlap > (a[2] as float) * tolerance:
				out.append({"side": side, "what": "fingers", "fingers": [a[3], b[3]],
					"phalanx": a[4], "depth": overlap})
	return out


## [method check] of the pose [param pose_name] (one of [constant GXDKHandProfile.POSE_NAMES])
## on every side, on the copies.
func check_pose(pose_name: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var c := pose_closures(pose_name)
	for s in get_sides():
		out.append_array(check(s, evaluate(s, c[0], c[1])))
	return out


## Closures and grab weight that show the pose [param pose_name] alone:
## [code][closures, held][/code].
static func pose_closures(pose_name: String) -> Array:
	match pose_name:
		"relaxed":
			return [uniform(0.0), 0.0]
		"controller":
			return [uniform(GXDKControllerFingersModifier3D.ON_CONTROLLER), 0.0]
		"closed":
			return [uniform(1.0), 0.0]
		"thumb_up":
			var c := uniform(1.0)
			c["thumb_up"] = 1.0
			return [c, 0.0]
	return [uniform(0.0), 1.0]


## Closures and grab weight that show the final pose [param final_pose] (one of
## [constant FINAL_POSES]) as the game does: [code][closures, held][/code].
func final_closures(final_pose: Dictionary) -> Array:
	if final_pose.has("closure"):
		return [uniform(final_pose["closure"]), 0.0]
	if final_pose.has("held"):
		return [uniform(0.0), final_pose["held"]]
	var i: Array = final_pose["inputs"]
	controller.use_profile(profile)
	return [controller.compute_closures(i[0], i[1], i[2], i[3], i[4] if i.size() > 4 else 0.0),
		0.0]


## Where finger [param f] takes its values from in the final pose [param final_pose], so that
## every finger can be edited in every final pose: [code]{"final": the final pose that holds
## them, "pose": its pose, "weight": how much the shown finger is that pose (1 = exactly)}[/code].
## A finger of the final pose holds its own values. Any other one shows, as the game does, the
## pose its closure is nearest to (the index of "Fingers on the grip" is the hand at rest's);
## between two poses, the nearer one, with its weight. Empty if no final pose holds it.
func finger_source(final_pose: Dictionary, f: int) -> Dictionary:
	if f in final_pose["fingers"]:
		return {"final": final_pose, "pose": final_pose["pose"], "weight": 1.0}
	var c: Array = final_closures(final_pose)
	var closures: Dictionary = c[0]
	var pose_name := "relaxed"
	var weight := 1.0
	if float(c[1]) >= 0.5:
		pose_name = "grab"
		weight = c[1]
	elif f == 0 and float(closures.get("thumb_up", 0.0)) >= 0.5:
		pose_name = "thumb_up"
		weight = closures["thumb_up"]
	else:
		var x: float = closures[FINGERS[f]]
		var on := GXDKControllerFingersModifier3D.ON_CONTROLLER
		var stops: Array = [[0.0, "relaxed"], [on, "controller"], [1.0, "closed"]]
		var best: Array = stops[0]
		for stop: Array in stops:
			if absf(x - stop[0]) < absf(x - best[0]):
				best = stop
		pose_name = best[1]
		var span := on if x < on else 1.0 - on
		weight = 1.0 - absf(x - best[0]) / span if span > 0.0 else 1.0
	for fp: Dictionary in FINAL_POSES:
		if fp["pose"] == pose_name and f in fp["fingers"]:
			return {"final": fp, "pose": pose_name, "weight": clampf(weight, 0.0, 1.0)}
	return {}


## The controller state of [constant GXDKHandProfile.STATE_NAMES] the final pose
## [param final_pose] is, where its other fingers can be set apart; empty if none.
static func state_of(final_pose: Dictionary) -> String:
	var n: String = final_pose.get("name", "")
	return n if n in GXDKHandProfile.STATE_NAMES else ""


## true if finger [param f] is set apart in state [param state_name] in [param a] and not in
## [param b] or the other way round, or with other values.
static func state_finger_differs(state_name: String, f: int, a: GXDKHandProfile,
		b: GXDKHandProfile) -> bool:
	var on := a.has_state_finger(state_name, f)
	if on != b.has_state_finger(state_name, f):
		return true
	if not on:
		return false
	var pa := a.get_state_pose(state_name)
	var pb := b.get_state_pose(state_name)
	for p in finger_properties(f):
		if not is_equal_approx(float(pa.get(p)), float(pb.get(p))):
			return true
	return false


## The values (property -> value) that make the fingers set apart in final pose
## [param final_pose] (a controller state) of [param pose], a state pose, those of
## [param from]: only the ones that change; a finger [param from] does not set apart is only
## disabled.
static func state_values(final_pose: Dictionary, from: GXDKHandProfile,
		pose: GXDKFingerPoses) -> Dictionary:
	var out := {}
	var state := state_of(final_pose)
	if state == "":
		return out
	for f in FINGERS.size():
		if f in final_pose["fingers"]:
			continue
		var props := finger_properties(f)
		var on := from.has_state_finger(state, f)
		for p in props:
			var v: Variant = on if p == props[0] \
				else (from.get_state_pose(state).get(p) if on else pose.get(p))
			if pose.get(p) != v:
				out[p] = v
	return out


## The fingers set apart in final pose [param final_pose] (a controller state) from
## [param from] (the draft) into [param to] (the applied profile): a state pose of its own
## (inside the profile's file, a copy if it had one with a file), dropped when it has no finger
## left.
static func copy_state(final_pose: Dictionary, from: GXDKHandProfile, to: GXDKHandProfile) -> void:
	var state := state_of(final_pose)
	if state == "":
		return
	var mine := to.get_state_pose(state)
	if mine == null or (not mine.resource_path.is_empty() and not "::" in mine.resource_path):
		mine = mine.duplicate() as GXDKFingerPoses if mine else GXDKFingerPoses.new()
	var values := state_values(final_pose, from, mine)
	for p: String in values:
		mine.set(p, values[p])
	for f in FINGERS.size():
		if not f in final_pose["fingers"] \
				and bool(mine.get(GXDKFingerPoseSolver.ENABLED_PROPERTIES[f])):
			to.state_poses[state] = mine
			return
	to.state_poses.erase(state)


## The final pose called [param final_name], or an empty dictionary.
static func find_final_pose(final_name: String) -> Dictionary:
	for fp: Dictionary in FINAL_POSES:
		if fp["name"] == final_name:
			return fp
	return {}


## [GXDKFingerPoses] properties of finger [param f] (index in [constant FINGERS]): enabled,
## spread and the three curls; the thumb, also its twist.
static func finger_properties(f: int) -> Array[String]:
	var out: Array[String] = [GXDKFingerPoseSolver.ENABLED_PROPERTIES[f],
		GXDKFingerPoseSolver.SPREAD_PROPERTIES[f]]
	for p: String in GXDKFingerPoseSolver.CURL_PROPERTIES[f]:
		out.append(p)
	if f == 0:
		out.append("thumb_metacarpal_twist")
	return out


## [GXDKHandProfile] properties of finger [param f] shared by every pose: its roll and how much
## it is copied from its rest (the last one is shared by the index, middle, ring and little).
static func profile_properties(f: int) -> Array[String]:
	return [GXDKHandProfile.ROLL_PROPERTIES[f], GXDKHandProfile.REST_RELATIVE_PROPERTIES[f]]


## true if the final pose [param final_pose] is not the same in [param a] and [param b] (its
## fingers in its pose, their roll and copy from rest, and the other fingers set apart in it).
static func final_differs(final_pose: Dictionary, a: GXDKHandProfile, b: GXDKHandProfile) -> bool:
	var state := state_of(final_pose)
	if state != "":
		for f in FINGERS.size():
			if not f in final_pose["fingers"] and state_finger_differs(state, f, a, b):
				return true
	var pa := a.get_pose_or_default(final_pose["pose"])
	var pb := b.get_pose_or_default(final_pose["pose"])
	for f: int in final_pose["fingers"]:
		for p in finger_properties(f):
			if not is_equal_approx(float(pa.get(p)), float(pb.get(p))):
				return true
		for r: String in profile_properties(f):
			var va: Variant = a.get(r)
			if not (va.is_equal_approx(b.get(r)) if va is Vector3
					else is_equal_approx(va, b.get(r))):
				return true
	return false


## A profile whose poses are copies (of [param from]'s or the kit's) and with its roll and copy
## from rest: the draft the dock edits before applying. It has a pose for every state of
## [member GXDKHandProfile.state_poses] (a copy of [param from]'s, or one with no finger
## enabled).
static func draft_of(from: GXDKHandProfile) -> GXDKHandProfile:
	var d := GXDKHandProfile.new()
	for pose_name: String in GXDKHandProfile.POSE_NAMES:
		d.set_pose(pose_name, (from.get_pose_or_default(pose_name) if from
			else GXDKHandProfile.get_default_pose(pose_name)).duplicate() as GXDKFingerPoses)
	for state: String in GXDKHandProfile.STATE_NAMES:
		var p := from.get_state_pose(state) if from else null
		d.state_poses[state] = p.duplicate() as GXDKFingerPoses if p else GXDKFingerPoses.new()
	for f in FINGERS.size():
		for r: String in profile_properties(f):
			d.set(r, from.get(r) if from else GXDKHandProfile.new().get(r))
	return d


## Proposes every pose for this hand in [member profile] (it should be a draft, see
## [method draft_of]): the kit's poses; on an avatar, the copy from rest of the thumb and of the
## other fingers if their base rests far from the GXDK one's ([method rest_relative_for]), then
## the thumb's roll that turns its pad towards the index in the fist; then, in each pose, the
## fingers that go into the palm or into each other open or move apart a little at a time until
## the check passes. Returns what it changed, as lines of text.
func propose() -> Array[String]:
	var notes: Array[String] = []
	for pose_name: String in GXDKHandProfile.POSE_NAMES:
		profile.set_pose(pose_name, GXDKHandProfile.get_default_pose(pose_name).duplicate())
	var blank := GXDKHandProfile.new()
	for f in FINGERS.size():
		for r: String in profile_properties(f):
			profile.set(r, blank.get(r))
	if kind == AVATAR:
		notes.append_array(_propose_rest_relative())
		var roll := _propose_thumb_roll()
		if absf(roll) > 0.0:
			notes.append("thumb roll %.1f°: its pad faces the index" % rad_to_deg(roll))
	for pose_name: String in ["closed", "grab", "controller", "relaxed", "thumb_up"]:
		notes.append_array(_fix_pose(pose_name))
	return notes


## Avatar only: how far (degrees) the base of finger [param f] (index in [constant FINGERS])
## rests from the GXDK one's, the most of both sides ([method GXDKArmsModifier3D.get_rest_offset]).
func rest_offset(f: int) -> float:
	var most := 0.0
	if kind != AVATAR:
		return most
	for s in get_sides():
		most = maxf(most, rad_to_deg(arms.get_rest_offset(_skeletons[s], s, f, _gxdk[s])))
	return most


## The copy from rest (0..1) the proposal gives the thumb ([param thumb]) or the other fingers
## when their base rests [param degrees] from the GXDK one's: 0 up to
## [constant REST_RELATIVE_START], 1 from [constant REST_RELATIVE_FULL].
static func rest_relative_for(degrees: float, thumb := true) -> float:
	var a: float = REST_RELATIVE_START.x if thumb else REST_RELATIVE_START.y
	var b: float = REST_RELATIVE_FULL.x if thumb else REST_RELATIVE_FULL.y
	return clampf((degrees - a) / (b - a), 0.0, 1.0)


## A line of text for a problem of [method check].
static func describe(problem: Dictionary) -> String:
	var names: Array = problem["fingers"].map(func(f: int) -> String: return FINGERS[f])
	var side := "left" if problem["side"] == 0 else "right"
	var mm := snappedf(problem["depth"] * 1000.0, 0.1)
	if problem["what"] == "palm":
		return "%s %s: phalanx %d %s mm into the palm" % [side, names[0],
			problem["phalanx"] + 1, mm]
	return "%s %s and %s: %s mm into each other" % [side, names[0], names[1], mm]
#endregion


#region Private functions
func _setup() -> void:
	controller = GXDKControllerFingersModifier3D.new()
	arms = GXDKArmsModifier3D.new()
	_holder = Node3D.new()
	_holder.name = "GXDKFingerPoseRig"
	_holder.visible = false
	for sk in _skeletons:
		if sk != null:
			sk.add_child(_holder, false, Node.INTERNAL_MODE_BACK)
			break
	if kind == AVATAR:
		var skel := _skeletons[0]
		var refs: Array[Transform3D] = [Transform3D(), Transform3D()]
		arms.configure(skel, _bones, refs, Vector3.BACK, Vector3.UP)
		for s in 2:
			if not arms.has_side(s):
				_skeletons[s] = null
				continue
			var scene := load(GXDKPlayerAvatar.GXDK_HAND_SCENES[s]) as PackedScene
			var hand := scene.instantiate()
			_gxdk[s] = _copy_skeleton(_find_skeleton(hand))
			hand.free()
			_holder.add_child(_gxdk[s])
			for f in FINGERS.size():
				for b in arms.get_finger_chain(s, f):
					_start[s][b] = skel.get_bone_pose_rotation(b)
	for s in 2:
		if _skeletons[s] != null and (s == 0 or _skeletons[1] != _skeletons[0]):
			_scratch[s] = _copy_skeleton(_skeletons[s])
			_holder.add_child(_scratch[s])
		elif _skeletons[s] != null:
			_scratch[s] = _scratch[0]


# The copy from rest of the thumb and of the other fingers (the one that rests furthest), from
# how far their bases rest from the GXDK hand's.
func _propose_rest_relative() -> Array[String]:
	var notes: Array[String] = []
	var thumb := rest_offset(0)
	profile.thumb_rest_relative = rest_relative_for(thumb)
	if profile.thumb_rest_relative > 0.0:
		notes.append("thumb copied %d%% from its rest: its metacarpal rests %.0f° from the GXDK one"
			% [roundi(profile.thumb_rest_relative * 100.0), thumb])
	var fingers := 0.0
	for f in range(1, FINGERS.size()):
		fingers = maxf(fingers, rest_offset(f))
	profile.fingers_rest_relative = rest_relative_for(fingers, false)
	if profile.fingers_rest_relative > 0.0:
		notes.append("fingers copied %d%% from their rest: their bases rest up to %.0f° from the "
			% [roundi(profile.fingers_rest_relative * 100.0), fingers] + "GXDK ones")
	return notes


# The thumb's metacarpal roll (right hand) that best turns the pad of its two last phalanges
# towards the index's middle joint in the fist; 0 if it gains almost nothing.
func _propose_thumb_roll() -> float:
	var sides := get_sides()
	if sides.is_empty():
		return 0.0
	var s: int = sides[-1]
	var c := uniform(1.0)
	var cost := func(roll: float) -> float:
		profile.thumb_roll = Vector3(roll, 0.0, 0.0)
		var skel := evaluate(s, c)
		var index: PackedInt32Array = arms.get_finger_chain(s, 1)
		var thumb: PackedInt32Array = arms.get_finger_chain(s, 0)
		if index.size() < 2 or thumb.size() < 3:
			return 0.0
		var target := skel.get_bone_global_pose(index[1]).origin
		var total := 0.0
		for k in [1, 2]:
			var at := skel.get_bone_global_pose(thumb[k]).origin
			total -= arms.get_palmar_direction(skel, s, 0, k).dot((target - at).normalized())
		return total
	var best := 0.0
	var best_cost: float = cost.call(0.0)
	var zero_cost := best_cost
	for step: float in [3.0, 0.5]:
		var center := best
		var span := 60.0 if step > 1.0 else 3.0
		var v := -span
		while v <= span + 0.001:
			var r := deg_to_rad(clampf(rad_to_deg(center) + v if step < 1.0 else v, -60.0, 60.0))
			var cc: float = cost.call(r)
			if cc < best_cost:
				best_cost = cc
				best = r
			v += step
	# Less than ~2 degrees of better aim on both phalanges: no roll.
	if zero_cost - best_cost < 0.04:
		best = 0.0
	else:
		# The smallest roll that gets two thirds of the gain: a large roll twists the skin at the
		# thumb's base for little more aim.
		var enough := zero_cost - (zero_cost - best_cost) * 2.0 / 3.0
		var step := deg_to_rad(0.5) * signf(best)
		var r := 0.0
		while absf(r) < absf(best) and cost.call(r) > enough:
			r += step
		best = r
	profile.thumb_roll = Vector3(best, 0.0, 0.0)
	return best


# Total depth of the problems of the pose [param pose_name] on every side.
func _pose_depth(pose_name: String) -> Array:
	var c := pose_closures(pose_name)
	var found: Array[Dictionary] = []
	for s in get_sides():
		found.append_array(check(s, evaluate(s, c[0], c[1])))
	var total := 0.0
	for f in found:
		total += f["depth"]
	return [total, found]


# Opens or moves apart, a few degrees at a time, the fingers of the pose [param pose_name] that
# go into the palm or into each other, while that lowers the total depth.
func _fix_pose(pose_name: String) -> Array[String]:
	var notes: Array[String] = []
	var pose := profile.get_pose(pose_name)
	var state := _pose_depth(pose_name)
	var changed := {}
	for i in 40:
		if (state[1] as Array).is_empty():
			break
		var fingers := {}
		for pr: Dictionary in state[1]:
			for f: int in pr["fingers"]:
				fingers[f] = true
		var best_total: float = state[0]
		var best_tweak := {}
		for f: int in fingers:
			for tweak in _tweaks(pose, f):
				var before := {}
				for p: String in tweak:
					before[p] = pose.get(p)
					pose.set(p, tweak[p])
				var total: float = _pose_depth(pose_name)[0]
				for p: String in before:
					pose.set(p, before[p])
				if total < best_total - 1e-5:
					best_total = total
					best_tweak = tweak
		if best_tweak.is_empty():
			break
		for p: String in best_tweak:
			pose.set(p, best_tweak[p])
			changed[p.get_slice("_", 0)] = true
		state = _pose_depth(pose_name)
	if not changed.is_empty():
		notes.append("%s: %s adjusted so they do not go into the palm or each other" % [pose_name,
			", ".join(changed.keys())])
	if not (state[1] as Array).is_empty():
		notes.append("%s: still %s" % [pose_name, describe(state[1][0])])
	return notes


# Small changes to try on finger [param f] of [param pose]: open it by 3° (the thumb, its two
# last joints) or spread it 2° to either side.
static func _tweaks(pose: GXDKFingerPoses, f: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var curls: Array = GXDKFingerPoseSolver.CURL_PROPERTIES[f]
	var open := {}
	for k in range(1 if f == 0 else 0, 3):
		var v: float = pose.get(curls[k])
		if v > 0.0:
			open[curls[k]] = maxf(v - deg_to_rad(3.0), 0.0)
	if not open.is_empty():
		out.append(open)
	var spread: String = GXDKFingerPoseSolver.SPREAD_PROPERTIES[f]
	for direction in [-1.0, 1.0]:
		var v := clampf(pose.get(spread) + direction * deg_to_rad(2.0), deg_to_rad(-20.0),
			deg_to_rad(20.0))
		if not is_equal_approx(v, pose.get(spread)):
			out.append({spread: v})
	return out


# A skeleton with the same bones, rests and poses as [param from], outside the tree.
static func _copy_skeleton(from: Skeleton3D) -> Skeleton3D:
	var sk := Skeleton3D.new()
	for i in from.get_bone_count():
		sk.add_bone(from.get_bone_name(i))
	for i in from.get_bone_count():
		sk.set_bone_parent(i, from.get_bone_parent(i))
		sk.set_bone_rest(i, from.get_bone_rest(i))
		sk.set_bone_pose(i, from.get_bone_pose(i))
	return sk


static func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var s := _find_skeleton(c)
		if s:
			return s
	return null
#endregion
