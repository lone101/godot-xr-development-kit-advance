#-------------------------------------------------------------------------------
# gxdk_finger_pose_gizmo.gd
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

## Editor only: the handles of the "GXDK Finger Poses" dock in the 3D viewport.
##
## On the node whose hand the dock edits, while in the edit mode: per finger of the edited final
## pose, its tip (drag to close or open it, keeping its shape), its middle joint (drag to spread
## it; on the thumb, its base: flex and towards the fingers) and, on an avatar's thumb, a handle
## beside it for its roll. With the dock's "Joints" handles there is also one in the middle of
## each phalanx, which turns that phalanx alone about its joint (the base one: curl and spread),
## and with "Joints and roll", on an avatar, one beside each phalanx for its roll
## ([constant JOINT_HANDLES], [constant ROLL_HANDLES]). Each drag searches the value that brings
## the handle closest to the mouse, within the sliders' limits, with the game's code (the dock's
## rig), and is one undo step. The phalanges the check flags are drawn in red.


#region Constants
const SESSION := "res://addons/gxdk_advance/editor/finger_pose/gxdk_finger_pose_session.gd"
const RIG := "res://addons/gxdk_advance/editor/finger_pose/gxdk_finger_pose_rig.gd"
## Handle kinds (see [method get_handles]): the finger's tip, its middle joint and the roll of
## the thumb's metacarpal.
const TIP := 0
const SPREAD := 1
const THUMB_ROLL := 2
## Handle kind of phalanx [code]k[/code] (0 base … 2 tip) of a finger: [code]BEND + k[/code], in
## the middle of the phalanx, turns it about its joint.
const BEND := 3
## Handle kind of the roll of phalanx [code]k[/code]: [code]ROLL + k[/code], beside the phalanx
## (avatar only; the thumb's metacarpal has [constant THUMB_ROLL] instead).
const ROLL := 6
## The session's [code]handle_detail[/code] from which the phalanx handles and the roll handles
## show.
const JOINT_HANDLES := 1
const ROLL_HANDLES := 2
## How far beside its phalanx a roll handle is, in finger radii (the thumb's metacarpal one: 3).
const ROLL_OFFSET := 2.0
#endregion


#region Private variables
var _dock: Control
# Handle drag: [values of the pose, roll] when it started.
var _drag_restore: Array = []
#endregion


#region Public functions
func _init(dock: Control) -> void:
	_dock = dock
	create_handle_material("handles")
	create_handle_material("joints", false, _joint_texture())
	create_material("problems", Color(1.0, 0.25, 0.2), false, true)


func _get_gizmo_name() -> String:
	return "GXDKFingerPoses"


func _get_priority() -> int:
	return 1


func _has_gizmo(node: Node3D) -> bool:
	return is_instance_valid(_dock) and _dock.editing and node == _dock.target


func _redraw(gizmo: EditorNode3DGizmo) -> void:
	gizmo.clear()
	if not _has_gizmo(gizmo.get_node_3d()):
		return
	var handles := get_handles()
	# The phalanx and roll handles have their own, smaller, mark.
	for joints: bool in [false, true]:
		var ids := PackedInt32Array()
		var points := PackedVector3Array()
		for id: int in handles:
			if (handle_kind(id) >= BEND) == joints:
				ids.append(id)
				points.append(handles[id])
		if not ids.is_empty():
			gizmo.add_handles(points, get_material("joints" if joints else "handles", gizmo), ids)
	var lines := PackedVector3Array()
	for seg: Array in get_problem_segments():
		lines.append(seg[0])
		lines.append(seg[1])
	if not lines.is_empty():
		gizmo.add_lines(lines, get_material("problems", gizmo))


func _get_handle_name(_gizmo: EditorNode3DGizmo, handle_id: int, _secondary: bool) -> String:
	return handle_name(handle_id)


# Called once when a drag starts (as the grab pose gizmo does).
func _get_handle_value(_gizmo: EditorNode3DGizmo, handle_id: int, _secondary: bool) -> Variant:
	begin_drag(handle_id)
	return handle_id


func _set_handle(gizmo: EditorNode3DGizmo, handle_id: int, _secondary: bool, camera: Camera3D,
		screen_pos: Vector2) -> void:
	drag(handle_id, camera, screen_pos)
	gizmo.get_node_3d().update_gizmos()


func _commit_handle(gizmo: EditorNode3DGizmo, handle_id: int, _secondary: bool,
		_restore: Variant, cancel: bool) -> void:
	end_drag(handle_id, cancel)
	gizmo.get_node_3d().update_gizmos()


## The phalanges flagged by the dock's last check in the pose shown: [code][a, b][/code]
## segments in the target's space.
func get_problem_segments() -> Array:
	var out := []
	var rig: RefCounted = _dock.rig
	if not _dock.editing or rig == null or not _dock.showing_final:
		return out
	var pv: Array = _dock.preview
	var final_name: String = _dock.final_pose["name"]
	for pr: Dictionary in _dock.problems:
		if pr["final"] != final_name:
			continue
		var s: int = pr["side"]
		var to_target := _to_target(s)
		var skel: Skeleton3D = rig.evaluate(s, pv[0], pv[1])
		for ph: Array in rig.shapes(s, skel)["phalanges"]:
			if ph[3] in pr["fingers"] and (pr["what"] == "fingers" or ph[4] == pr["phalanx"]):
				out.append([to_target * (ph[0] as Vector3), to_target * (ph[1] as Vector3)])
	return out


## Handles of every finger the dock's edited final pose shows (its own and those it shows from
## another pose, see the session's [code]finger_sources[/code]), in the target's space:
## id -> position.
## Per side and finger: the tip (closes and opens it), the middle joint (spreads it; on the thumb,
## flex and towards the fingers) and, on an avatar's thumb, the roll of its metacarpal. From the
## session's [code]handle_detail[/code] [constant JOINT_HANDLES], the middle of each phalanx
## (turns it about its joint; the base one: curl and spread) and, from [constant ROLL_HANDLES] on
## an avatar, a handle beside each phalanx (its roll). Ids: side * 100 + kind * 10 + finger
## ([method handle_id]; kinds [constant TIP], [constant SPREAD], [constant THUMB_ROLL],
## [constant BEND] + phalanx and [constant ROLL] + phalanx).
func get_handles() -> Dictionary:
	var out := {}
	var rig: RefCounted = _dock.rig
	if not _dock.editing or rig == null:
		return out
	var pv: Array = _dock.preview
	var fingers: Array = []
	var sources: Array = _dock.finger_sources
	for f in 5:
		if not (sources[f] as Dictionary).is_empty():
			fingers.append(f)
	var detail: int = _dock.handle_detail
	for s: int in _dock.sides:
		var skel: Skeleton3D = rig.evaluate(s, pv[0], pv[1])
		var to_target := _to_target(s)
		var points := _handle_points(s, skel)
		for id: int in points:
			var kind := handle_kind(id)
			if (kind >= ROLL and detail < ROLL_HANDLES) or (kind >= BEND and detail < JOINT_HANDLES):
				continue
			if (id % 10) in fingers:
				out[id] = to_target * (points[id] as Vector3)
	return out


## Id of the handle of kind [param kind] of finger [param finger] (0 thumb … 4 little) of side
## [param side] (0 left, 1 right).
static func handle_id(side: int, kind: int, finger: int) -> int:
	return side * 100 + kind * 10 + finger


## Kind of handle [param id] ([constant TIP], [constant SPREAD], [constant THUMB_ROLL],
## [constant BEND] + phalanx or [constant ROLL] + phalanx).
static func handle_kind(id: int) -> int:
	return (id / 10) % 10


## Name of handle [param id].
static func handle_name(id: int) -> String:
	var labels: Array[String] = load(SESSION).FINGER_LABELS
	var f := id % 10
	var kind := handle_kind(id)
	var side := "Left " if id < 100 else "Right "
	var finger := labels[f].to_lower()
	match kind:
		TIP:
			return side + finger + " tip (close / open)"
		SPREAD:
			return side + finger + (" base (flex / towards fingers)"
				if f == 0 else " middle joint (spread)")
		THUMB_ROLL:
			return side + "thumb roll"
	var phalanges: Array = ["metacarpal", "base phalanx", "tip phalanx"] if f == 0 \
		else ["base phalanx", "middle phalanx", "tip phalanx"]
	if kind >= ROLL:
		return "%s%s %s (roll)" % [side, finger, phalanges[kind - ROLL]]
	var k := kind - BEND
	var what := "curl"
	if k == 0:
		what = "flex / towards fingers" if f == 0 else "curl / spread"
	return "%s%s %s (%s)" % [side, finger, phalanges[k], what]


## A handle drag starts: the preview shows the edited final pose as the game does. A finger
## inherited in a controller state is set apart in it first (the session's
## [code]own_finger()[/code], its own undo step), unless the handle is a roll one (the roll is
## the same in every pose).
func begin_drag(id: int) -> void:
	_dock.select_final_pose(_dock.final_pose["name"])
	var kind := handle_kind(id)
	if kind != THUMB_ROLL and kind < ROLL \
			and (_dock.finger_sources[id % 10] as Dictionary).get("inherited", false):
		_dock.own_finger(id % 10)
	var values := {}
	var pose: GXDKFingerPoses = _edited_pose(id % 10)
	if pose == null:
		return
	for p: String in load(RIG).finger_properties(id % 10):
		values[p] = pose.get(p)
	var roll := {}
	for r: String in GXDKHandProfile.ROLL_PROPERTIES:
		roll[r] = _dock.draft.get(r)
	_drag_restore = [values, roll]


## Handle [param id] is dragged to [param screen_pos] of [param camera]'s viewport: the finger
## takes the value that brings the handle closest to the mouse, within the sliders' limits.
func drag(id: int, camera: Camera3D, screen_pos: Vector2) -> void:
	var rig: RefCounted = _dock.rig
	if _drag_restore.is_empty() or rig == null:
		return
	var session: GDScript = load(SESSION)
	var ranges: Array[Vector2] = session.PARAM_RANGES
	var s := 0 if id < 100 else 1
	var f := id % 10
	var kind := handle_kind(id)
	var to_screen: Transform3D = (_dock.target as Node3D).global_transform * _to_target(s)
	var c: Array = rig.final_closures(_dock.final_pose)
	var cost := func() -> float:
		var skel: Skeleton3D = rig.evaluate(s, c[0], c[1])
		var p: Variant = _handle_points(s, skel).get(id)
		if p == null:
			return INF
		return camera.unproject_position(to_screen * (p as Vector3)).distance_squared_to(
			screen_pos)
	var pose: GXDKFingerPoses = _edited_pose(f)
	if pose == null:
		return
	var draft: GXDKHandProfile = _dock.draft
	var props: Array = GXDKFingerPoseSolver.CURL_PROPERTIES[f]
	var spread: String = GXDKFingerPoseSolver.SPREAD_PROPERTIES[f]
	var set_spread := func(v: float) -> void: pose.set(spread, deg_to_rad(v))
	# The base joint has two turns: its curl (the thumb: towards the fingers) and its spread.
	var fit_base := func() -> void:
		var set_curl := func(v: float) -> void: pose.set(props[0], deg_to_rad(v))
		for i in 2:
			_fit_1d(set_curl, ranges[1], cost)
			_fit_1d(set_spread, ranges[0], cost)
	if kind == TIP:
		# Closes or opens the finger keeping its shape: its curls grow together.
		var joints: Array = [1, 2] if f == 0 else [0, 1, 2]
		var start: Dictionary = _drag_restore[0]
		var shape := []
		var largest := 0.0
		for k: int in joints:
			shape.append(rad_to_deg(start[props[k]]))
			largest = maxf(largest, absf(shape[-1]))
		if largest < 1.0:
			shape = [1.0, 1.0] if f == 0 else [1.0, 1.0, 0.75]
			largest = 1.0
		_fit_1d(func(t: float) -> void:
			for i in joints.size():
				var lim: Vector2 = ranges[joints[i] + 1]
				pose.set(props[joints[i]], deg_to_rad(clampf(shape[i] / largest * t, lim.x,
					lim.y))), Vector2(0.0, 90.0), cost)
	elif kind == SPREAD:
		if f > 0:
			_fit_1d(set_spread, ranges[0], cost)
		else:
			fit_base.call()
	elif kind == THUMB_ROLL or kind >= ROLL:
		var k := 0 if kind == THUMB_ROLL else kind - ROLL
		var prop: String = GXDKHandProfile.ROLL_PROPERTIES[f]
		_fit_1d(func(v: float) -> void:
			var r: Vector3 = draft.get(prop)
			r[k] = deg_to_rad(v)
			draft.set(prop, r), session.ROLL_RANGE, cost)
	elif kind == BEND:
		fit_base.call()
	else:
		# One phalanx about its joint: its curl alone.
		var k := kind - BEND
		_fit_1d(func(v: float) -> void: pose.set(props[k], deg_to_rad(v)), ranges[k + 1], cost)
	_dock.refresh()


## The drag of handle [param _id] ends: with [param cancel] the values go back; otherwise they are
## one undo step.
func end_drag(id: int, cancel: bool) -> void:
	if _drag_restore.is_empty():
		return
	var pose: GXDKFingerPoses = _edited_pose(id % 10)
	var draft: GXDKHandProfile = _dock.draft
	var before: Dictionary = _drag_restore[0]
	var roll_before: Dictionary = _drag_restore[1]
	_drag_restore = []
	if cancel:
		for p: String in before:
			pose.set(p, before[p])
		for p: String in roll_before:
			draft.set(p, roll_before[p])
		_dock.refresh()
		return
	var undo: EditorUndoRedoManager = _dock.undo_redo
	undo.create_action("GXDK: Drag finger", UndoRedo.MERGE_DISABLE, draft)
	for p: String in before:
		if pose.get(p) != before[p]:
			undo.add_do_property(pose, p, pose.get(p))
			undo.add_undo_property(pose, p, before[p])
	for p: String in roll_before:
		if draft.get(p) != roll_before[p]:
			undo.add_do_property(draft, p, draft.get(p))
			undo.add_undo_property(draft, p, roll_before[p])
	undo.commit_action()
	_dock.refresh()
#endregion


#region Private functions
# The draft's pose that holds finger [param f]'s values in the edited final pose (null if none).
func _edited_pose(f: int) -> GXDKFingerPoses:
	var src: Dictionary = _dock.finger_sources[f]
	return src.get("edited") as GXDKFingerPoses


# Searches [param setter]'s value in [param limits] (degrees) that makes [param cost] smallest:
# every 3 degrees, then every 0.25 around the best.
static func _fit_1d(setter: Callable, limits: Vector2, cost: Callable) -> void:
	var best := limits.x
	var best_cost := INF
	for step: float in [3.0, 0.25]:
		var lo := limits.x if step > 1.0 else maxf(best - 3.0, limits.x)
		var hi := limits.y if step > 1.0 else minf(best + 3.0, limits.y)
		var v := lo
		while v <= hi + 0.001:
			setter.call(v)
			var c: float = cost.call()
			if c < best_cost:
				best_cost = c
				best = v
			v += step
	setter.call(best)


# Handle points of side [param s] of [param skel], in skeleton space (see get_handles()): every
# kind, whatever the session's handle_detail.
func _handle_points(s: int, skel: Skeleton3D) -> Dictionary:
	var out := {}
	var rig: RefCounted = _dock.rig
	var shapes: Dictionary = rig.shapes(s, skel)
	if shapes.is_empty():
		return out
	var avatar: bool = rig.kind == rig.AVATAR
	var thumb_mid := {}
	for ph: Array in shapes["phalanges"]:
		var f: int = ph[3]
		var k: int = ph[4]
		var a: Vector3 = ph[0]
		var b: Vector3 = ph[1]
		out[handle_id(s, TIP, f)] = b
		if k == 1:
			out[handle_id(s, SPREAD, f)] = a
			if f == 0:
				thumb_mid = {"a": a, "b": b, "r": ph[2]}
		if k > 2:
			continue
		out[handle_id(s, BEND + k, f)] = (a + b) * 0.5
		if avatar and not (f == 0 and k == 0):
			# Beside the phalanx, on a fixed side of its bone: it turns with its roll.
			var chain: PackedInt32Array = rig.arms.get_finger_chain(s, f)
			if k < chain.size():
				var beside := _beside(skel.get_bone_global_pose(chain[k]).basis.x, b - a)
				if beside != Vector3.ZERO:
					out[handle_id(s, ROLL + k, f)] = (a + b) * 0.5 \
						+ beside * (ph[2] as float) * ROLL_OFFSET
	if avatar and not thumb_mid.is_empty():
		# Beside the thumb's base phalanx, on a fixed side of the metacarpal: it turns with the
		# roll.
		var chain: PackedInt32Array = rig.arms.get_finger_chain(s, 0)
		var beside := _beside(skel.get_bone_global_pose(chain[0]).basis.x,
			thumb_mid["b"] - thumb_mid["a"])
		if beside != Vector3.ZERO:
			out[handle_id(s, THUMB_ROLL, 0)] = (thumb_mid["a"] + thumb_mid["b"]) * 0.5 \
				+ beside * (thumb_mid["r"] as float) * 3.0
	return out


# [param side] without its part along [param axis], normalized (zero if it is along it).
static func _beside(side: Vector3, axis: Vector3) -> Vector3:
	axis = axis.normalized()
	var out := side - axis * side.dot(axis)
	return out.normalized() if out.length_squared() > 1e-10 else Vector3.ZERO


# The mark of the phalanx and roll handles: a ring, smaller than the finger handles' dot.
static func _joint_texture() -> Texture2D:
	var size := 12
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := Vector2(size - 1, size - 1) * 0.5
	for y in size:
		for x in size:
			var d := Vector2(x, y).distance_to(center)
			if d <= 5.5:
				image.set_pixel(x, y, Color(1.0, 1.0, 1.0) if d >= 2.5 else Color(0.1, 0.1, 0.1))
	return ImageTexture.create_from_image(image)


# From the skeleton space of side [param s] to the target's space.
func _to_target(s: int) -> Transform3D:
	var skel: Skeleton3D = _dock.rig.get_skeleton(s)
	return (_dock.target as Node3D).global_transform.affine_inverse() * skel.global_transform
#endregion
