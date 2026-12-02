#-------------------------------------------------------------------------------
# gxdk_gaze_pointer.gd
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
class_name GXDKGazePointer
extends GXDKPointer

## Selects what the player looks at by keeping the gaze on it (dwell).
##
## A child of the [XRCamera3D]: the ray goes along the head's -Z or, with [member use_eye_tracking]
## and a device that tracks the eyes, along the eye gaze (the [XRPositionalTracker]
## [member eye_tracker_name], pose [member eye_pose_name], under the [XROrigin3D]). When the gaze
## stays on a selectable target for [member dwell_time], within [member dwell_tolerance], it is
## selected, and a ring at the gaze point fills meanwhile.[br][br]
## Selectable targets, from the collider the ray hits:[br]
## - a 2D UI panel in 3D ([GXDKUI2Din3D]) or anything with [code]_xr_pointer_input[/code]: it gets
##   the same focus, move, press and release events as from a [GXDKPointer] (the click lands where
##   the player looks);[br]
## - a [GXDKPressButton] (the collider or one of its ancestors): it is pressed with
##   [method GXDKPressButton.press];[br]
## - a node with [code]_xr_dwell_selected(pointer, point)[/code] or in the group
##   [constant SELECTABLE_GROUP] (the collider or one of its ancestors).[br]
## [signal dwell_selected] is emitted in every case. The player's own [GXDKCollisionHand]s and
## body do not block the gaze. After a selection, the gaze has to leave the
## target (or move beyond the tolerance) before it can select again. It works for players without
## hands free and as an accessibility option; the game turns it on and off with
## [member GXDKPointer.enabled].

## Emitted when the gaze starts dwelling on [param target].
signal dwell_started(target: Node, point: Vector3)

## Emitted when the gaze leaves [param target] before it is selected.
signal dwell_cancelled(target: Node)

## Emitted when [param target] is selected by looking at it for [member dwell_time].
signal dwell_selected(target: Node, point: Vector3)

## Group of the nodes that can be selected by looking at them, without a method.
const SELECTABLE_GROUP := &"gxdk_dwell_select"

## Seconds the gaze must stay on a target to select it.
@export_range(0.2, 5.0, 0.05, "suffix:s") var dwell_time: float = 1.0

## How far the gaze may wander while dwelling, as an angle from where it started.
@export_range(0.0, 15.0, 0.1, "radians_as_degrees") var dwell_tolerance: float = deg_to_rad(3.0)

## Use the eyes' direction when the device tracks them; otherwise (or when the eye tracking is
## lost) the head's.
@export var use_eye_tracking: bool = true

## Tracker of the eye gaze (OpenXR's eye gaze interaction creates [code]/user/eyes_ext[/code]).
@export var eye_tracker_name: StringName = &"/user/eyes_ext"

## Pose of [member eye_tracker_name]: the name of the eye gaze pose action in the action map.
@export var eye_pose_name: StringName = &"default"

@export_group("Ring")

## Show the progress ring at the gaze point while it dwells on a target.
@export var show_ring: bool = true

## Colour of the ring.
@export var ring_color: Color = Color(1.0, 1.0, 1.0, 0.9):
	set(value):
		ring_color = value
		if _ring:
			_ring_material.set_shader_parameter("color", ring_color)

## Size of the ring at 1 m (it grows with the distance, so it looks the same size).
@export_range(0.005, 0.2, 0.001, "suffix:m") var ring_size: float = 0.04

@export_group("")

var _ring: MeshInstance3D
var _ring_material: ShaderMaterial
var _dwell_target: Node
var _dwell_point: Vector3
var _dwell_elapsed: float = 0.0
var _dwell_done: bool = false
var _using_eyes: bool = false


## The target the gaze dwells on now, or null.
func get_dwell_target() -> Node:
	return _dwell_target if is_instance_valid(_dwell_target) else null


## How far the dwell on the current target is, from 0 to 1 (1 once it is selected).
func get_dwell_progress() -> float:
	if not get_dwell_target():
		return 0.0
	return 1.0 if _dwell_done else clampf(_dwell_elapsed / dwell_time, 0.0, 1.0)


## True when the gaze comes from the eye tracker this frame (false: the head).
func is_using_eye_tracking() -> bool:
	return _using_eyes


## The selectable target for [param collider] (itself or the ancestor that takes the selection),
## or null.
static func get_selectable(collider: Node) -> Node:
	if not collider:
		return null
	if collider.has_method("_xr_pointer_input"):
		return collider
	var node := collider
	while node:
		if node is GXDKPressButton or node.has_method("_xr_dwell_selected") \
				or node.is_in_group(SELECTABLE_GROUP):
			return node
		node = node.get_parent()
	return null


func _init() -> void:
	show_laser = false
	cast_distance = 10.0
	collision_mask = GXDKPhysicsLayers.WORLD | GXDKPhysicsLayers.UI_POINTER
	collide_with_areas = true
	collide_with_bodies = true


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if not GXDK.get_xr_origin(self):
		warnings.push_back("This node should be a child of the XRCamera3D, under an XROrigin3D.")
	return warnings


func _ready() -> void:
	super()
	_ring_material = ShaderMaterial.new()
	_ring_material.shader = \
		preload("res://addons/godot-xr-development-kit/shaders/dwell_ring.gdshader")
	_ring_material.set_shader_parameter("color", ring_color)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = _ring_material
	_ring = MeshInstance3D.new()
	_ring.mesh = quad
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.top_level = true
	_ring.visible = false
	add_child(_ring, false, Node.INTERNAL_MODE_BACK)


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if not enabled:
		_cancel_dwell()
		_released()
		_loose_focus()
		_ring.visible = false
		return

	_update_gaze()
	_raycast.force_raycast_update()
	# The player's own hands and body do not block the gaze.
	for i in 4:
		var hit := _raycast.get_collider() as CollisionObject3D
		if not hit or not (hit is GXDKCollisionHand or hit.is_ancestor_of(self)):
			break
		_raycast.add_exception(hit)
		_raycast.force_raycast_update()
	if not _raycast.is_colliding():
		_cancel_dwell()
		_released()
		_loose_focus()
		_ring.visible = false
		return

	var point := _raycast.get_collision_point()
	var collider := _raycast.get_collider() as CollisionObject3D
	if collider != _focus_on:
		_released()
	if collider:
		_focus(collider, point)
		if _interacting_point != point:
			_moved(point)
	else:
		_loose_focus()

	var target := get_selectable(collider)
	if not target:
		_cancel_dwell()
		_ring.visible = false
		return
	if target != _dwell_target or _beyond_tolerance(point):
		_cancel_dwell()
		_dwell_target = target
		_dwell_point = point
		_dwell_elapsed = 0.0
		_dwell_done = false
		dwell_started.emit(target, point)
	elif not _dwell_done:
		_dwell_elapsed += delta
		if _dwell_elapsed >= dwell_time:
			_select(target, point)
	_update_ring(point)


# Places this node along the eye gaze, or on its parent (the head).
func _update_gaze() -> void:
	_using_eyes = false
	if use_eye_tracking:
		var origin := GXDK.get_xr_origin(self)
		var tracker := XRServer.get_tracker(eye_tracker_name) as XRPositionalTracker
		if origin and tracker:
			var pose := tracker.get_pose(eye_pose_name)
			if pose and pose.has_tracking_data \
					and pose.tracking_confidence != XRPose.XR_TRACKING_CONFIDENCE_NONE:
				global_transform = origin.global_transform * pose.get_adjusted_transform()
				_using_eyes = true
				return
	transform = Transform3D()


func _beyond_tolerance(point: Vector3) -> bool:
	var from := global_position
	var a := (_dwell_point - from).normalized()
	var b := (point - from).normalized()
	return a.angle_to(b) > dwell_tolerance


func _select(target: Node, point: Vector3) -> void:
	_dwell_done = true
	if target.has_method("_xr_pointer_input"):
		# A click where the player looks.
		_pressed()
		_released()
	elif target is GXDKPressButton:
		target.press(self)
	if target.has_method("_xr_dwell_selected"):
		target._xr_dwell_selected(self, point)
	dwell_selected.emit(target, point)


func _cancel_dwell() -> void:
	if is_instance_valid(_dwell_target) and not _dwell_done:
		dwell_cancelled.emit(_dwell_target)
	_dwell_target = null
	_dwell_elapsed = 0.0
	_dwell_done = false


func _update_ring(point: Vector3) -> void:
	if not show_ring:
		_ring.visible = false
		return
	var from := global_position
	var distance := from.distance_to(point)
	# -Z away from the eye, so the quad's front (+Z) faces it.
	var direction := (point - from).normalized()
	var up := global_basis.y if absf(direction.dot(global_basis.y)) < 0.99 else global_basis.z
	var facing := Basis.looking_at(direction, up)
	var size := ring_size * maxf(distance, 0.1)
	_ring.global_transform = Transform3D(facing.scaled(Vector3(size, size, size)),
		point - direction * 0.005)
	_ring_material.set_shader_parameter("progress", get_dwell_progress())
	_ring.visible = true
