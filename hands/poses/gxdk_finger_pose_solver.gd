#-------------------------------------------------------------------------------
# gxdk_finger_pose_solver.gd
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
class_name GXDKFingerPoseSolver
extends RefCounted

## GXDK Finger Pose Solver
##
## Solver of the grab pose of a GXDK hand (the glTFs of [code]hands/gltf/[/code]) on an object
## ([GXDKGrabSurface]). It works in a [GXDKGrabPoint]'s space: that of the
## [code]MiddleMetacarpal[/code] bone oriented to Godot, which is where [GXDKPickup] puts the hand
## when grabbing. There the palm faces +X on the left hand and -X on the right one, and the
## fingers go towards -Z.[br]
## - [method place_on_surface]: places the palm on a point of the surface, aligned with its
##   normal and with the knuckles along the object's longest side, without the palm going through
##   it.
## - [method solve]: closes each finger from open, phalanx by phalanx, until its skin touches the
##   surface (at [member contact_margin]); the phalanx that touches stops and the next ones keep
##   closing. Returns a [GXDKFingerPoses] with the five fingers enabled, which
##   [GXDKFingerPosesModifier3D] applies as is (same rotation maths).[br]
## The checks use the skin of the hand's mesh (vertices with their weights), so "touching" means
## the visible mesh reaches the surface, not an approximate capsule.[br][br]
## [b]By script[/b] (an [EditorScript], a tool or a headless test), without the "GXDK Grab Pose"
## dock: [method solve_grab_point] places the hand at a point and normal of a body, closes the
## fingers and leaves the [GXDKGrabPoint] added to the body, ready to save;
## [method solve_grab_pose] only computes it. The dock uses the same computation.


#region Enums
## Finger.
enum Finger { THUMB, INDEX, MIDDLE, RING, LITTLE }
#endregion


#region Constants
## Scene of the GXDK left hand.
const LEFT_HAND_SCENE := "res://addons/gxdk_advance/hands/gltf/LeftHandHumanoid.gltf"
## Scene of the GXDK right hand.
const RIGHT_HAND_SCENE := \
	"res://addons/gxdk_advance/hands/gltf/RightHandHumanoid.gltf"
## Name of each finger in the bones.
const FINGER_NAMES: Array[String] = ["Thumb", "Index", "Middle", "Ring", "Little"]
## Bones of each finger that are turned, from the base to the tip.
const CHAIN_BONES: Array = [
	["ThumbMetacarpal", "ThumbProximal", "ThumbDistal"],
	["IndexProximal", "IndexIntermediate", "IndexDistal"],
	["MiddleProximal", "MiddleIntermediate", "MiddleDistal"],
	["RingProximal", "RingIntermediate", "RingDistal"],
	["LittleProximal", "LittleIntermediate", "LittleDistal"],
]
## [GXDKFingerPoses] properties with the curl of each phalanx (from the base to the tip).
const CURL_PROPERTIES: Array = [
	["thumb_metacarpal_curl", "thumb_proximal_curl", "thumb_distal_curl"],
	["index_proximal_curl", "index_intermediate_curl", "index_distal_curl"],
	["middle_proximal_curl", "middle_intermediate_curl", "middle_distal_curl"],
	["ring_proximal_curl", "ring_intermediate_curl", "ring_distal_curl"],
	["little_proximal_curl", "little_intermediate_curl", "little_distal_curl"],
]
## [GXDKFingerPoses] properties with each finger's spread.
const SPREAD_PROPERTIES: Array[String] = [
	"thumb_spread", "index_spread", "middle_spread", "ring_spread", "little_spread"]
## [GXDKFingerPoses] properties that enable each finger.
const ENABLED_PROPERTIES: Array[String] = [
	"thumb_enabled", "index_enabled", "middle_enabled", "ring_enabled", "little_enabled"]
## Distance (m) from the metacarpal to the part of the palm that rests on the object, towards the
## fingers.
const GRIP_DEPTH := 0.055
## Palm bones (they are not turned).
const PALM_BONES: Array[String] = [
	"Hand", "IndexMetacarpal", "MiddleMetacarpal", "RingMetacarpal", "LittleMetacarpal"]
#endregion


#region Static variables
# Mesh data of each hand, read once.
static var _cache: Dictionary = {}
#endregion


#region Public variables
## Hand: 0 left, 1 right.
var hand: int = 0
## Gap (m) left between each phalanx's skin and the surface when it stops. Negative, it sinks
## (soft objects).
var contact_margin: float = 0.001
## Gap (m) between the palm and the surface when placing it with [method place_on_surface].
var palm_clearance: float = 0.004
## Step (radians) each joint closes with before refining the contact.
var step: float = deg_to_rad(2.0)
## Minimum (open) curl of each joint, in radians. Index 0 for the thumb and 1 for the other
## fingers. On the fingers: x base, y middle, z tip. On the thumb: x its spread
## ([code]thumb_spread[/code], which on the GXDK hands bends it towards the palm), y base
## ([code]thumb_proximal_curl[/code]) and z tip ([code]thumb_distal_curl[/code]); its
## [code]thumb_metacarpal_curl[/code] (which brings it towards the fingers) is not solved: see
## [member thumb_opposition].
var min_curl: Array[Vector3] = [Vector3(deg_to_rad(-20.0), 0.0, 0.0),
	Vector3(deg_to_rad(-10.0), 0.0, 0.0)]
## Maximum curl of each joint (like [member min_curl]).
var max_curl: Array[Vector3] = [
	Vector3(deg_to_rad(20.0), deg_to_rad(60.0), deg_to_rad(80.0)),
	Vector3(deg_to_rad(90.0), deg_to_rad(90.0), deg_to_rad(80.0))]
## Where each finger starts closing from (like [member min_curl]): the thumb, fully open.
var start_curl: Array[Vector3] = [Vector3(deg_to_rad(-20.0), 0.0, 0.0), Vector3.ZERO]
## How much each joint closes per step, relative (like [member min_curl]).
var curl_rate: Array[Vector3] = [Vector3(1.0, 1.0, 1.0), Vector3(1.0, 1.0, 0.75)]
## Turn of the thumb towards the fingers ([code]thumb_metacarpal_curl[/code]) it closes with, if
## the starting poses of [method solve] do not bring the thumb.
var thumb_opposition: float = deg_to_rad(20.0)
#endregion


#region Private variables
var _names: PackedStringArray = []
var _parents: PackedInt32Array = []
var _rests: Array[Transform3D] = []
# Current global poses (grab point space) of each bone.
var _globals: Array[Transform3D] = []
var _rest_globals: Array[Transform3D] = []
var _chains: Array = []
# Skin: per vertex, 4 influences (bone, weight and vertex in the bone's space).
var _skin_bones: PackedInt32Array = []
var _skin_weights: PackedFloat32Array = []
var _skin_points: PackedVector3Array = []
# Vertices of each phalanx (finger * 3 + phalanx) and of the palm.
var _segments: Array[PackedInt32Array] = []
var _palm: PackedInt32Array = []
var _palm_point: Vector3
var _report: Array[Dictionary] = []
#endregion


#region Public functions
## Creates a solver for hand [param p_hand] (0 left, 1 right). The mesh data is read once per
## hand.
static func create(p_hand: int) -> GXDKFingerPoseSolver:
	var s := GXDKFingerPoseSolver.new()
	s.hand = p_hand
	if not _cache.has(p_hand):
		_cache[p_hand] = s._read_hand(LEFT_HAND_SCENE if p_hand == 0 else RIGHT_HAND_SCENE)
	s._apply_data(_cache[p_hand])
	return s


## Returns [code]true[/code] if the hand's mesh could be read.
func is_valid() -> bool:
	return not _skin_points.is_empty()


## Direction the palm faces, in the grab point's space.
func get_palm_normal() -> Vector3:
	return Vector3(1.0 if hand == 0 else -1.0, 0.0, 0.0)


## Centre of the palm's skin, in the grab point's space.
func get_palm_point() -> Vector3:
	return _palm_point


## Global transform of the grab point that rests the palm on [param point] (global) of
## [param surface], facing against [param normal]. The knuckles go along the object's longest side
## in that plane; if no side is clearly longer, the turn of [param reference] is kept (for
## example, the current grab point's). The thumb points where [param reference]'s Y points. If the
## palm goes through the object, it is moved out along the normal.
func place_on_surface(surface: GXDKGrabSurface, point: Vector3, normal: Vector3,
		reference: Basis) -> Transform3D:
	var n := normal.normalized()
	var ref := reference.orthonormalized()
	var y := _knuckle_axis(surface, n, ref)
	var x := -n * get_palm_normal().x
	var b := Basis(x, y, x.cross(y)).orthonormalized()
	var t := Transform3D(b, point + n * palm_clearance - b * _palm_point)
	_reset_pose()
	for i in 50:
		if not surface.touches(_points(_palm, t), palm_clearance * 0.5):
			break
		t.origin += n * 0.002
	return t


## Closes the fingers on [param surface] with the hand at [param hand_transform] (global, the grab
## point's). It keeps the spread of [param base] (if any) and returns new poses with the five
## fingers enabled. [method get_report] says what each finger touched.
func solve(surface: GXDKGrabSurface, hand_transform: Transform3D,
		base: GXDKFingerPoses = null) -> GXDKFingerPoses:
	var poses := GXDKFingerPoses.new()
	_report.clear()
	_reset_pose()
	for f in 5:
		var fixed := 0.0
		if f == Finger.THUMB:
			fixed = base.thumb_metacarpal_curl if base and base.thumb_enabled else thumb_opposition
		elif base and base.get(ENABLED_PROPERTIES[f]):
			fixed = base.get(SPREAD_PROPERTIES[f])
		var r := _close_finger(f, surface, hand_transform, fixed)
		_store(poses, f, r["curl"], fixed)
		_report.append(r)
	return poses


## Result of the last [method solve], one dictionary per finger: [code]curl[/code] (Vector3, like
## [member min_curl]),
## [code]touching[/code] (phalanges that touch, from the base to the tip),
## [code]penetrating[/code] ([code]true[/code] if it already went through the object when open)
## and [code]distance[/code] (final minimum gap, m).
func get_report() -> Array[Dictionary]:
	return _report


## Minimum gap (m, negative if it goes through) of each finger and of the palm (index 5) with the
## hand at [param hand_transform] and the poses [param poses] (without poses, at rest). With shapes
## only queried through physics, [constant GXDKGrabSurface.FAR] or [code]-PROBE_RADIUS[/code].
func get_distances(surface: GXDKGrabSurface, hand_transform: Transform3D,
		poses: GXDKFingerPoses = null) -> PackedFloat32Array:
	_set_pose(poses)
	var out := PackedFloat32Array()
	for f in 5:
		var idx := PackedInt32Array()
		for j in 3:
			idx.append_array(_segments[f * 3 + j])
		out.append(surface.get_min_distance(_points(idx, hand_transform)))
	out.append(surface.get_min_distance(_points(_palm, hand_transform)))
	return out


## Skin of the whole hand (global vertices) with the hand at [param hand_transform] and the poses
## [param poses].
func get_skin(hand_transform: Transform3D, poses: GXDKFingerPoses = null) -> PackedVector3Array:
	_set_pose(poses)
	var idx := PackedInt32Array()
	idx.resize(_skin_points.size() / 4)
	for i in idx.size():
		idx[i] = i
	return _points(idx, hand_transform)


## Global position of a bone (for example [code]"IndexTip"[/code], without the hand's prefix)
## with the hand at [param hand_transform] and the poses [param poses].
func get_bone_position(bone: String, hand_transform: Transform3D,
		poses: GXDKFingerPoses = null) -> Vector3:
	_set_pose(poses)
	var i := _names.find(("Left" if hand == 0 else "Right") + bone)
	return hand_transform * _globals[i].origin if i >= 0 else hand_transform.origin


## Places the hand of hand [param p_hand] (0 left, 1 right) on [param body] at [param point]
## (global, on or next to its collision shapes) against [param normal], closes the fingers on its
## shapes and adds the resulting [GXDKGrabPoint] (transform and [member GXDKGrabPoint.finger_poses])
## as a child of [param body], named [code]GrabPoint<n>[/code] and owned by the body's scene
## ([member Node.owner] of the body, or the body if it is the root), so saving the scene keeps it.
## [param reference] decides the turn as in [method place_on_surface]; with
## [param both_hands] the point serves both hands (with the pose of [param p_hand]). The body must
## be inside the tree. Returns the new point, or null if the hand's mesh could not be read or the
## body has no shapes. Example from an [EditorScript]:
## [codeblock]
## var body := get_scene().get_node("Mug") as CollisionObject3D
## var point := GXDKFingerPoseSolver.solve_grab_point(body, body.global_position
##         + Vector3(0, 0, 0.04), Vector3.BACK, 1)
## [/codeblock]
static func solve_grab_point(body: CollisionObject3D, point: Vector3, normal: Vector3,
		p_hand := 1, reference := Basis(), both_hands := false) -> GXDKGrabPoint:
	return create(p_hand).add_grab_point(body, point, normal, reference, both_hands)


## Computes, with this solver's hand and settings, the grab point that rests the palm on
## [param point] (global) of [param body] against [param normal] and closes the fingers (see
## [method place_on_surface] and [method solve]; [param base] keeps its spread). Returns
## [code]{ "transform": Transform3D (global), "finger_poses": GXDKFingerPoses,
## "report": Array[Dictionary] }[/code], or an empty dictionary if the hand's mesh could not be
## read or the body has no shapes. It adds nothing to the scene. [param surface] replaces the
## body's collision shapes (for example [method GXDKGrabSurface.from_meshes], what the dock uses).
func solve_grab_pose(body: CollisionObject3D, point: Vector3, normal: Vector3,
		reference := Basis(), base: GXDKFingerPoses = null,
		surface: GXDKGrabSurface = null) -> Dictionary:
	if not is_valid() or not body:
		return {}
	if not surface:
		surface = GXDKGrabSurface.from_body(body)
	if surface.is_empty():
		return {}
	var xform := place_on_surface(surface, point, normal, reference)
	var poses := solve(surface, xform, base)
	return { "transform": xform, "finger_poses": poses, "report": get_report().duplicate() }


## Like [method solve_grab_point], with this solver's hand and settings
## ([member palm_clearance], [member contact_margin]...).
func add_grab_point(body: CollisionObject3D, point: Vector3, normal: Vector3,
		reference := Basis(), both_hands := false) -> GXDKGrabPoint:
	var pose := solve_grab_pose(body, point, normal, reference)
	if pose.is_empty():
		return null
	var grab_point := GXDKGrabPoint.new()
	var n := 1
	while body.has_node("GrabPoint%d" % n):
		n += 1
	grab_point.name = "GrabPoint%d" % n
	grab_point.left_hand = both_hands or hand == 0
	grab_point.right_hand = both_hands or hand == 1
	grab_point.finger_poses = pose["finger_poses"]
	body.add_child(grab_point, true)
	grab_point.owner = body.owner if body.owner else body
	grab_point.global_transform = pose["transform"]
	return grab_point


## Transform of the grab point of the other hand that grabs the object mirrored: reflects
## [param grab_transform] (in the object's space) in the object's X = 0 plane. The GXDK hands are
## symmetric in the grab point's X, so the same poses work.
static func mirror_transform(grab_transform: Transform3D) -> Transform3D:
	var s := Basis.from_scale(Vector3(-1, 1, 1))
	return Transform3D(s * grab_transform.basis * s, s * grab_transform.origin)
#endregion


#region Private functions
func _read_hand(path: String) -> Dictionary:
	var data := {}
	var scene := load(path) as PackedScene
	if not scene:
		push_error("GXDKFingerPoseSolver: can't load %s" % path)
		return data
	var root := scene.instantiate() as Node3D
	var skels := root.find_children("*", "Skeleton3D", true, false)
	var meshes := root.find_children("*", "MeshInstance3D", true, false)
	if skels.is_empty() or meshes.is_empty():
		root.free()
		return data
	var sk := skels[0] as Skeleton3D
	var prefix := "Left" if path == LEFT_HAND_SCENE else "Right"
	var orient := Basis.from_euler(Vector3(0.5 * PI, 0.5 * -PI, 0.0)) if prefix == "Left" \
		else Basis.from_euler(Vector3(0.5 * PI, PI, 0.5 * PI))
	var mm := sk.find_bone(prefix + "MiddleMetacarpal")
	var to_frame := (sk.get_bone_global_rest(mm) * Transform3D(orient, Vector3())).affine_inverse()
	var names := PackedStringArray()
	var parents := PackedInt32Array()
	var rests: Array[Transform3D] = []
	for i in sk.get_bone_count():
		names.append(sk.get_bone_name(i))
		parents.append(sk.get_bone_parent(i))
		rests.append(sk.get_bone_rest(i))
	data["names"] = names
	data["parents"] = parents
	data["rests"] = rests
	data["to_frame"] = to_frame
	var mi := meshes[0] as MeshInstance3D
	var arrays := mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / maxi(verts.size(), 1)
	var skin := mi.skin
	var bind_bone := PackedInt32Array()
	var bind_pose: Array[Transform3D] = []
	for k in skin.get_bind_count():
		var b := skin.get_bind_bone(k)
		if b < 0:
			b = sk.find_bone(skin.get_bind_name(k))
		bind_bone.append(b)
		bind_pose.append(skin.get_bind_pose(k))
	var sb := PackedInt32Array()
	var sw := PackedFloat32Array()
	var sp := PackedVector3Array()
	for v in verts.size():
		# The 4 heaviest influences.
		for k in 4:
			if k < per:
				var bind := bones[v * per + k]
				sb.append(bind_bone[bind])
				sw.append(weights[v * per + k])
				sp.append(bind_pose[bind] * verts[v])
			else:
				sb.append(0)
				sw.append(0.0)
				sp.append(Vector3.ZERO)
	data["skin_bones"] = sb
	data["skin_weights"] = sw
	data["skin_points"] = sp
	root.free()
	return data


func _apply_data(data: Dictionary) -> void:
	if data.is_empty():
		return
	_names = data["names"]
	_parents = data["parents"]
	_rests = data["rests"]
	_skin_bones = data["skin_bones"]
	_skin_weights = data["skin_weights"]
	_skin_points = data["skin_points"]
	var to_frame: Transform3D = data["to_frame"]
	var prefix := "Left" if hand == 0 else "Right"
	# Global rest poses, already in the grab point's space.
	_rest_globals.clear()
	for i in _rests.size():
		var p := _parents[i]
		_rest_globals.append((_rest_globals[p] if p >= 0 else to_frame) * _rests[i])
	_globals = _rest_globals.duplicate()
	_chains.clear()
	for f in 5:
		var chain := PackedInt32Array()
		for b: String in CHAIN_BONES[f]:
			chain.append(_names.find(prefix + b))
		_chains.append(chain)
	# Each vertex goes with the bone that weighs most on it; the tip, with the last phalanx.
	var owner_of := {}
	for f in 5:
		for j in 3:
			owner_of[_chains[f][j]] = f * 3 + j
		var tip := _names.find(prefix + FINGER_NAMES[f] + "Tip")
		if tip >= 0:
			owner_of[tip] = f * 3 + 2
	var palm_bones := []
	for b: String in PALM_BONES:
		palm_bones.append(_names.find(prefix + b))
	_segments.clear()
	for i in 15:
		_segments.append(PackedInt32Array())
	_palm = PackedInt32Array()
	for v in _skin_points.size() / 4:
		var best := 0
		for k in 4:
			if _skin_weights[v * 4 + k] > _skin_weights[v * 4 + best]:
				best = k
		var bone := _skin_bones[v * 4 + best]
		if owner_of.has(bone):
			_segments[owner_of[bone]].append(v)
		elif bone in palm_bones:
			_palm.append(v)
	_palm_point = _find_palm_point()


# Point of the palm that rests on the object: on the middle finger's line, [constant GRIP_DEPTH]
# from the metacarpal (near the base of the fingers, like GXDKPickup's detection_offset), on the
# skin that protrudes most where the palm faces in that band.
func _find_palm_point() -> Vector3:
	var side := get_palm_normal().x
	var top := -INF
	for p in _points(_palm, Transform3D()):
		if absf(p.z + GRIP_DEPTH) < 0.02 and absf(p.y) < 0.03:
			top = maxf(top, p.x * side)
	if top == -INF:
		return Vector3(0.0, 0.0, -GRIP_DEPTH)
	return Vector3(top * side, 0.0, -GRIP_DEPTH)


func _knuckle_axis(surface: GXDKGrabSurface, n: Vector3, ref: Basis) -> Vector3:
	var ref_y := (ref.y - n * n.dot(ref.y))
	if ref_y.length_squared() < 1e-6:
		ref_y = ref.z - n * n.dot(ref.z)
	ref_y = ref_y.normalized()
	var axis := Vector3.ZERO
	if surface.body:
		var aabb := surface.get_local_aabb()
		var b := (surface.body as Node3D).global_basis.orthonormalized()
		# Size of each axis of the object in the palm's plane.
		var best := -1.0
		var second := -1.0
		var best_axis := Vector3.ZERO
		for a in 3:
			var dir: Vector3 = b[a]
			var proj := dir - n * n.dot(dir)
			var extent := aabb.size[a] * proj.length()
			if extent > best:
				second = best
				best = extent
				best_axis = proj
			elif extent > second:
				second = extent
		if best > 1.25 * maxf(second, 0.0) and best_axis.length_squared() > 1e-6:
			axis = best_axis.normalized()
	if axis == Vector3.ZERO:
		axis = ref_y
	if axis.dot(ref_y) < 0.0:
		axis = -axis
	return axis


func _reset_pose() -> void:
	for i in _globals.size():
		_globals[i] = _rest_globals[i]


func _set_pose(poses: GXDKFingerPoses) -> void:
	_reset_pose()
	if not poses:
		return
	for f in 5:
		if not poses.get(ENABLED_PROPERTIES[f]):
			continue
		var c := Vector3(poses.get(CURL_PROPERTIES[f][0]), poses.get(CURL_PROPERTIES[f][1]),
			poses.get(CURL_PROPERTIES[f][2]))
		var spread: float = poses.get(SPREAD_PROPERTIES[f])
		if f == Finger.THUMB:
			_pose_finger(f, Vector3(spread, c.y, c.z), c.x)
		else:
			_pose_finger(f, c, spread)


# Stores in poses the degrees of freedom a of a finger (see min_curl) and its fixed value.
func _store(poses: GXDKFingerPoses, f: int, a: Vector3, fixed: float) -> void:
	poses.set(ENABLED_PROPERTIES[f], true)
	if f == Finger.THUMB:
		poses.thumb_spread = a.x
		poses.thumb_metacarpal_curl = fixed
		poses.thumb_proximal_curl = a.y
		poses.thumb_distal_curl = a.z
		return
	poses.set(SPREAD_PROPERTIES[f], fixed)
	for j in 3:
		poses.set(CURL_PROPERTIES[f][j], a[j])


# Turns a finger's phalanges like GXDKFingerPosesModifier3D and recomputes their global poses
# (and those of its tip). a are its degrees of freedom (see min_curl) and fixed, the spread on the
# fingers or the turn towards the fingers on the thumb.
func _pose_finger(f: int, a: Vector3, fixed: float) -> void:
	var side := 1.0 if hand == 1 else -1.0
	var chain: PackedInt32Array = _chains[f]
	var spread := a.x if f == Finger.THUMB else fixed
	var curl := Vector3(fixed, a.y, a.z) if f == Finger.THUMB else a
	for j in 3:
		var bone := chain[j]
		var rest := _rests[bone]
		var basis := rest.basis
		if f == Finger.THUMB and j == 0:
			basis = basis.rotated(Vector3(1.0, 0.0, 0.0), spread)
			basis = basis.rotated(Vector3(0.0, 0.0, 1.0), curl[j] * side)
		elif j == 0:
			basis = basis.rotated(Vector3(0.0, 0.0, 1.0), spread * side)
			basis = basis.rotated(Vector3(1.0, 0.0, 0.0), curl[j])
		else:
			basis = basis.rotated(Vector3(1.0, 0.0, 0.0), curl[j])
		_globals[bone] = _globals[_parents[bone]] * Transform3D(basis, rest.origin)
	# Children of the last phalanx (the tip).
	for i in _globals.size():
		if _parents[i] == chain[2]:
			_globals[i] = _globals[chain[2]] * _rests[i]


func _points(idx: PackedInt32Array, xform: Transform3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(idx.size())
	for n in idx.size():
		var v := idx[n] * 4
		var p := Vector3.ZERO
		for k in 4:
			var w := _skin_weights[v + k]
			if w > 0.0:
				p += w * (_globals[_skin_bones[v + k]] * _skin_points[v + k])
		out[n] = xform * p
	return out


# First phalanx (from from_segment) that touches the surface, or -1.
func _first_hit(f: int, surface: GXDKGrabSurface, xform: Transform3D, a: Vector3,
		fixed: float, from_segment: int) -> int:
	_pose_finger(f, a, fixed)
	for j in range(from_segment, 3):
		if surface.touches(_points(_segments[f * 3 + j], xform), contact_margin):
			return j
	return -1


func _close_finger(f: int, surface: GXDKGrabSurface, xform: Transform3D,
		fixed: float) -> Dictionary:
	var row := 0 if f == Finger.THUMB else 1
	var lo := min_curl[row]
	var hi := max_curl[row]
	var rate := curl_rate[row]
	var a := start_curl[row].clamp(lo, hi)
	var r := { "curl": a, "touching": [false, false, false], "penetrating": false }
	if _first_hit(f, surface, xform, a, fixed, 0) >= 0:
		a = lo
		if _first_hit(f, surface, xform, a, fixed, 0) >= 0:
			r["penetrating"] = true
			r["curl"] = a
			r["distance"] = _finger_distance(f, surface, xform, a, fixed)
			return r
	var active := [true, true, true]
	for guard in 400:
		var first := active.find(true)
		if first < 0:
			break
		var cand := a
		for j in 3:
			if active[j]:
				cand[j] = minf(a[j] + step * rate[j], hi[j])
		if cand.is_equal_approx(a):
			break
		var hit := _first_hit(f, surface, xform, cand, fixed, first)
		if hit < 0:
			a = cand
			for j in 3:
				if active[j] and a[j] >= hi[j] - 1e-6:
					active[j] = false
			continue
		# Refines the contact between the free pose and the touching one.
		var t0 := 0.0
		var t1 := 1.0
		for i in 8:
			var tm := (t0 + t1) * 0.5
			if _first_hit(f, surface, xform, a.lerp(cand, tm), fixed, first) < 0:
				t0 = tm
			else:
				t1 = tm
		a = a.lerp(cand, t0)
		for j in hit + 1:
			active[j] = false
		r["touching"][hit] = true
	r["curl"] = a
	r["distance"] = _finger_distance(f, surface, xform, a, fixed)
	return r


func _finger_distance(f: int, surface: GXDKGrabSurface, xform: Transform3D, a: Vector3,
		fixed: float) -> float:
	_pose_finger(f, a, fixed)
	var idx := PackedInt32Array()
	for j in 3:
		idx.append_array(_segments[f * 3 + j])
	return surface.get_min_distance(_points(idx, xform))
#endregion
