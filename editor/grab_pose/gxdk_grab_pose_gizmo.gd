#-------------------------------------------------------------------------------
# gxdk_grab_pose_gizmo.gd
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
extends EditorNode3DGizmoPlugin

## The viewport side of the "GXDK Grab Pose" dock: the handles of the [GXDKGrabPoint] it edits and
## the preview hand.
##
## Only the point the dock edits shows them, and only in the dock's edit mode (its tab open).
## Handle 0 is the [b]pick point[/b], where the palm rests: dragging it slides the hand over the
## object's surface and, when released, the fingers close again. Handles 1-5 are the
## [b]fingertips[/b]: dragging one closes or opens that finger. Handles 6-10 are the
## [b]middle joints[/b]: dragging one spreads that finger. Each drag is one undo step. The preview
## hand is an internal child of the point (never saved), the same hand
## [member GXDKGrabPoint.show_hand] shows. The dock registers it; it has no [code]class_name[/code]:
## it only exists in the editor.


#region Constants
## Handle of the pick point.
const PICK := 0
## First fingertip handle (curl), thumb to little finger.
const TIP := 1
## First middle joint handle (spread), thumb to little finger.
const SPREAD := 6
const FINGER_NAMES: Array[String] = ["thumb", "index", "middle", "ring", "little"]
## Range (degrees) a fingertip handle closes the finger in, and a middle joint handle spreads it.
const CURL_RANGE := Vector2(0, 90)
const SPREAD_RANGE := Vector2(-20, 20)
#endregion


#region Private variables
var _dock: Control
var _plugin: EditorPlugin
var _drag_reference := Basis()
# Preview hand of the edited point.
var _preview: Node3D
var _preview_modifier: GXDKFingerPosesModifier3D
var _preview_point: GXDKGrabPoint
var _preview_hand := -1
#endregion


#region Public functions
func _init(dock: Control, plugin: EditorPlugin) -> void:
	_dock = dock
	_plugin = plugin
	create_material("normal", Color(1.0, 0.55, 0.1), false, true)
	create_material("finger", Color(0.3, 0.85, 1.0, 0.6), false, true)
	create_handle_material("pick")
	create_handle_material("tip")
	create_handle_material("spread")
	(get_material("pick") as StandardMaterial3D).albedo_color = Color(1.0, 0.55, 0.1)
	(get_material("tip") as StandardMaterial3D).albedo_color = Color(0.3, 0.85, 1.0)
	(get_material("spread") as StandardMaterial3D).albedo_color = Color(1.0, 0.35, 0.85)


func _get_gizmo_name() -> String:
	return "GXDKGrabPose"


func _get_priority() -> int:
	return 1


func _has_gizmo(node: Node3D) -> bool:
	return node is GXDKGrabPoint


func _redraw(gizmo: EditorNode3DGizmo) -> void:
	gizmo.clear()
	var point := gizmo.get_node_3d() as GXDKGrabPoint
	if not is_editing(point):
		return
	var data := get_handles(point)
	if data.is_empty():
		return
	var pick: Vector3 = data["pick"]
	var normal: Vector3 = data["normal"]
	var tips: PackedVector3Array = data["tips"]
	var joints: PackedVector3Array = data["joints"]
	gizmo.add_lines(PackedVector3Array([pick, pick + normal * 0.03]), get_material("normal", gizmo))
	var lines := PackedVector3Array()
	for f in 5:
		lines.append(joints[f])
		lines.append(tips[f])
	gizmo.add_lines(lines, get_material("finger", gizmo))
	gizmo.add_handles(PackedVector3Array([pick]), get_material("pick", gizmo),
		PackedInt32Array([PICK]))
	gizmo.add_handles(tips, get_material("tip", gizmo),
		PackedInt32Array([TIP, TIP + 1, TIP + 2, TIP + 3, TIP + 4]))
	gizmo.add_handles(joints, get_material("spread", gizmo),
		PackedInt32Array([SPREAD, SPREAD + 1, SPREAD + 2, SPREAD + 3, SPREAD + 4]))


func _get_handle_name(_gizmo: EditorNode3DGizmo, handle_id: int, _secondary: bool) -> String:
	if handle_id == PICK:
		return "Pick point"
	if handle_id < SPREAD:
		return "Curl %s" % FINGER_NAMES[handle_id - TIP]
	return "Spread %s" % FINGER_NAMES[handle_id - SPREAD]


func _get_handle_value(gizmo: EditorNode3DGizmo, handle_id: int, _secondary: bool) -> Variant:
	return begin_drag(gizmo.get_node_3d() as GXDKGrabPoint, handle_id)


func _set_handle(gizmo: EditorNode3DGizmo, handle_id: int, _secondary: bool, camera: Camera3D,
		screen_pos: Vector2) -> void:
	drag(gizmo.get_node_3d() as GXDKGrabPoint, handle_id, camera, screen_pos)


func _commit_handle(gizmo: EditorNode3DGizmo, handle_id: int, _secondary: bool,
		restore: Variant, cancel: bool) -> void:
	end_drag(gizmo.get_node_3d() as GXDKGrabPoint, handle_id, restore, cancel)


## [code]true[/code] if [param point] is the one the dock's edit mode works on.
func is_editing(point: GXDKGrabPoint) -> bool:
	return point != null and is_instance_valid(_dock) and _dock.is_editing() \
		and _dock.get_point() == point


## Positions of the handles in [param point]'s space: [code]pick[/code] (where the palm rests),
## [code]normal[/code] (out of the surface), [code]tips[/code] and [code]joints[/code] (the middle
## joint of each finger).
func get_handles(point: GXDKGrabPoint) -> Dictionary:
	var solver: GXDKFingerPoseSolver = _dock.make_solver(_hand_of(point))
	if not solver.is_valid():
		return {}
	var n := solver.get_palm_normal()
	var tips := PackedVector3Array()
	var joints := PackedVector3Array()
	for f in 5:
		var finger: String = GXDKFingerPoseSolver.FINGER_NAMES[f]
		tips.append(solver.get_bone_position(finger + "Tip", Transform3D(), point.finger_poses))
		joints.append(solver.get_bone_position(GXDKFingerPoseSolver.CHAIN_BONES[f][1],
			Transform3D(), point.finger_poses))
	return {
		"pick": solver.get_palm_point() + n * solver.palm_clearance,
		"normal": -n,
		"tips": tips,
		"joints": joints,
	}


## A drag of [param handle] starts. Returns what [method end_drag] needs to undo it.
func begin_drag(point: GXDKGrabPoint, handle: int) -> Array:
	_drag_reference = point.global_basis
	if handle != PICK:
		own_poses(point)
	var poses := point.finger_poses
	return [point.transform, poses, poses.duplicate() if poses else null]


## [param handle] is dragged to [param screen_pos] of [param camera]'s viewport. The pick point
## slides the hand over the surface; a fingertip closes or opens its finger and a middle joint
## spreads it, as close to the mouse as the finger can get.
func drag(point: GXDKGrabPoint, handle: int, camera: Camera3D, screen_pos: Vector2) -> void:
	if handle == PICK:
		var from := camera.project_ray_origin(screen_pos)
		var to := from + camera.project_ray_normal(screen_pos) * maxf(camera.far, 10.0)
		var surface: GXDKGrabSurface = _dock.get_surface()
		var hit := surface.intersect_ray(from, to)
		if hit.is_empty():
			return
		var normal: Vector3 = hit["normal"]
		if normal.is_zero_approx():
			normal = -camera.project_ray_normal(screen_pos)
		var solver: GXDKFingerPoseSolver = _dock.make_solver(_hand_of(point))
		point.global_transform = solver.place_on_surface(surface, hit["position"], normal,
			_drag_reference)
		return
	var spread := handle >= SPREAD
	var f := handle - (SPREAD if spread else TIP)
	fit_finger(point, f, spread, func(p: Vector3) -> float:
		return camera.unproject_position(p).distance_squared_to(screen_pos))
	point.update_gizmos()


## The drag of [param handle] ends. With [param cancel] it goes back to [param restore]; otherwise
## it is stored as one undo step (the pick point also closes the fingers again where the hand
## ended).
func end_drag(point: GXDKGrabPoint, handle: int, restore: Array, cancel: bool) -> void:
	var xform: Transform3D = restore[0]
	var poses_ref: GXDKFingerPoses = restore[1]
	var copy: GXDKFingerPoses = restore[2]
	if cancel:
		point.transform = xform
		if poses_ref and copy:
			copy_pose_values(copy, poses_ref)
		point.update_gizmos()
		return
	var undo := _plugin.get_undo_redo()
	if handle == PICK:
		var solver: GXDKFingerPoseSolver = _dock.make_solver(_hand_of(point))
		var solved := solver.solve(_dock.get_surface(), point.global_transform, point.finger_poses)
		undo.create_action("GXDK: Move pick point", UndoRedo.MERGE_DISABLE, point)
		undo.add_do_property(point, "transform", point.transform)
		undo.add_undo_property(point, "transform", xform)
		undo.add_do_property(point, "finger_poses", solved)
		undo.add_undo_property(point, "finger_poses", point.finger_poses)
		undo.commit_action()
		return
	var poses := point.finger_poses
	if not poses or not copy:
		return
	undo.create_action("GXDK: Drag finger", UndoRedo.MERGE_DISABLE, point)
	for prop in pose_properties():
		if poses.get(prop) != copy.get(prop):
			undo.add_do_property(poses, prop, poses.get(prop))
			undo.add_undo_property(poses, prop, copy.get(prop))
	undo.commit_action()


## Closes or opens finger [param f] (0 thumb … 4 little) of [param point] or, with
## [param spread], spreads it, to the value that makes [param cost] smallest; [param cost] takes the
## global position of the fingertip (or of the middle joint, with [param spread]). It changes the
## point's poses in place ([method end_drag] stores the undo step) and enables the finger.
func fit_finger(point: GXDKGrabPoint, f: int, spread: bool, cost: Callable) -> void:
	var poses := point.finger_poses
	if not poses:
		return
	var solver: GXDKFingerPoseSolver = _dock.make_solver(_hand_of(point))
	var g := point.global_transform
	var bone: String = GXDKFingerPoseSolver.CHAIN_BONES[f][1] if spread \
		else GXDKFingerPoseSolver.FINGER_NAMES[f] + "Tip"
	var limits := SPREAD_RANGE if spread else CURL_RANGE
	var trial := poses.duplicate() as GXDKFingerPoses
	var best := limits.x
	var best_cost := INF
	# Every 2 degrees, then every 0.25 degrees around the best one.
	for pass_step: float in [2.0, 0.25]:
		var lo := limits.x if pass_step > 1.0 else maxf(best - 2.0, limits.x)
		var hi := limits.y if pass_step > 1.0 else minf(best + 2.0, limits.y)
		var value := lo
		while value <= hi + 0.001:
			_set_finger_param(trial, f, spread, value)
			var c: float = cost.call(solver.get_bone_position(bone, g, trial))
			if c < best_cost:
				best_cost = c
				best = value
			value += pass_step
	_set_finger_param(poses, f, spread, best)
	poses.set(GXDKFingerPoseSolver.ENABLED_PROPERTIES[f], true)


## Shows the preview hand on [param point] (null hides it). A point with
## [member GXDKGrabPoint.show_hand] already shows its own.
func update_preview(point: GXDKGrabPoint) -> void:
	if point and (not point.is_inside_tree() or point.show_hand):
		point = null
	var hand := _hand_of(point) if point else -1
	if point and point == _preview_point and hand == _preview_hand and is_instance_valid(_preview):
		if _preview_modifier and _preview_modifier.finger_poses != point.finger_poses:
			_preview_modifier.finger_poses = point.finger_poses
		return
	_hide_preview()
	if not point:
		return
	var scene := load(GXDKFingerPoseSolver.LEFT_HAND_SCENE if hand == 0
		else GXDKFingerPoseSolver.RIGHT_HAND_SCENE) as PackedScene
	if not scene:
		return
	_preview = scene.instantiate() as Node3D
	point.add_child(_preview, false, Node.INTERNAL_MODE_BACK)
	var skeletons := _preview.find_children("*", "Skeleton3D", true, false)
	if not skeletons.is_empty():
		# The same placement as GXDKGrabPoint's preview: the MiddleMetacarpal at the point.
		var skeleton := skeletons[0] as Skeleton3D
		var bone := skeleton.find_bone(("Left" if hand == 0 else "Right") + "MiddleMetacarpal")
		var orient := Basis.from_euler(Vector3(0.5 * PI, 0.5 * -PI, 0.0)) if hand == 0 \
			else Basis.from_euler(Vector3(0.5 * PI, PI, 0.5 * PI))
		if bone != -1:
			_preview.transform = (skeleton.get_bone_global_pose(bone)
				* Transform3D(orient, Vector3())).inverse()
		_preview_modifier = GXDKFingerPosesModifier3D.new()
		_preview_modifier.finger_poses = point.finger_poses
		skeleton.add_child(_preview_modifier)
	_preview_point = point
	_preview_hand = hand


## Poses of [param point] that can be changed in place: if they are a shared file (or there are
## none), they are copied into the scene first, with undo, so the shared file does not change.
func own_poses(point: GXDKGrabPoint) -> GXDKFingerPoses:
	var poses := point.finger_poses
	if poses and not is_shared(poses):
		return poses
	poses = poses.duplicate() if poses else GXDKFingerPoses.new()
	var undo := _plugin.get_undo_redo()
	undo.create_action("GXDK: Own grab point poses", UndoRedo.MERGE_DISABLE, point)
	undo.add_do_property(point, "finger_poses", poses)
	undo.add_undo_property(point, "finger_poses", point.finger_poses)
	undo.commit_action()
	return poses


## [code]true[/code] if [param poses] is a file of its own (shared), not part of the scene.
static func is_shared(poses: GXDKFingerPoses) -> bool:
	return poses != null and not poses.resource_path.is_empty() \
		and not "::" in poses.resource_path


## Every property of a [GXDKFingerPoses] the dock edits.
static func pose_properties() -> Array[String]:
	var out: Array[String] = []
	for f in 5:
		out.append(GXDKFingerPoseSolver.ENABLED_PROPERTIES[f])
		out.append(GXDKFingerPoseSolver.SPREAD_PROPERTIES[f])
		for p: String in GXDKFingerPoseSolver.CURL_PROPERTIES[f]:
			out.append(p)
	return out


## Copies the values of [param from] into [param to].
static func copy_pose_values(from: GXDKFingerPoses, to: GXDKFingerPoses) -> void:
	for p in pose_properties():
		to.set(p, from.get(p))
#endregion


#region Private functions
func _hide_preview() -> void:
	if is_instance_valid(_preview):
		if _preview.get_parent():
			_preview.get_parent().remove_child(_preview)
		_preview.queue_free()
	_preview = null
	_preview_modifier = null
	_preview_point = null
	_preview_hand = -1


func _set_finger_param(poses: GXDKFingerPoses, f: int, spread: bool, degrees: float) -> void:
	var r := deg_to_rad(degrees)
	if spread:
		poses.set(GXDKFingerPoseSolver.SPREAD_PROPERTIES[f], r)
		return
	var curls: Array = GXDKFingerPoseSolver.CURL_PROPERTIES[f]
	if f == 0:
		# The thumb's metacarpal (opposition) stays; its two phalanges close together.
		poses.set(curls[1], r)
		poses.set(curls[2], r)
	else:
		poses.set(curls[0], r)
		poses.set(curls[1], r)
		poses.set(curls[2], r * 0.75)


static func _hand_of(point: GXDKGrabPoint) -> int:
	return 0 if point.left_hand else 1
#endregion
