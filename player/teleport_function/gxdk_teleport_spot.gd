#-------------------------------------------------------------------------------
# gxdk_teleport_spot.gd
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
class_name GXDKTeleportSpot
extends Node3D

## A fixed place to teleport to, with its own facing.
##
## When a [GXDKTeleport] aims within [member radius] of this node, its target jumps here: the
## player arrives on this node's position, facing its -Z (the editor shows it as an arrow), and
## the rotate input does nothing while [member fixed_facing]. The spot is highlighted while it is
## aimed at. With [member GXDKTeleport.spots_only], the teleport only goes to spots.

## Emitted when a teleport starts or stops aiming at this spot.
signal aimed_changed(aimed: bool)

## Emitted when a teleport brings the player here.
signal teleported_here(teleport: GXDKTeleport)

# Every spot in the tree.
static var _spots: Array[GXDKTeleportSpot] = []

## If disabled, no teleport goes here.
@export var enabled: bool = true:
	set(value):
		enabled = value
		_update_marker()

## Distance from the aimed point at which the target jumps to this spot, in metres.
@export_range(0.05, 5.0, 0.01) var radius: float = 0.4:
	set(value):
		radius = value
		_update_marker()

## The player arrives facing this node's -Z; the rotate input does nothing.
@export var fixed_facing: bool = true

## Show a disc and an arrow on the floor.
@export var show_marker: bool = true:
	set(value):
		show_marker = value
		_update_marker()

## Colour of the marker.
@export var color: Color = Color(0.3, 0.7, 1.0, 0.35):
	set(value):
		color = value
		_update_marker()

## Colour of the marker while a teleport aims at it.
@export var aimed_color: Color = Color(0.3, 1.0, 0.4, 0.7):
	set(value):
		aimed_color = value
		_update_marker()

var _aimed_by: Array[GXDKTeleport] = []
var _marker: MeshInstance3D
var _arrow: MeshInstance3D
var _material: StandardMaterial3D


## Every spot in the tree.
static func get_spots() -> Array[GXDKTeleportSpot]:
	return _spots


## The enabled spot closest to [param point] within its [member radius], or null.
static func find_spot(point: Vector3) -> GXDKTeleportSpot:
	var closest: GXDKTeleportSpot
	var closest_distance := INF
	for spot in _spots:
		if not spot.enabled or not spot.is_inside_tree():
			continue
		var distance := spot.global_position.distance_to(point)
		if distance <= spot.radius and distance < closest_distance:
			closest = spot
			closest_distance = distance
	return closest


## Where the player arrives: this node's position, upright, facing its -Z.
func get_arrival_transform(up: Vector3 = Vector3.UP) -> Transform3D:
	var forward := -global_basis.z
	forward = (forward - forward.project(up))
	if forward.length_squared() < 0.0001:
		forward = global_basis.y.slide(up)
	forward = forward.normalized()
	var x := forward.cross(up).normalized()
	return Transform3D(Basis(x, up, x.cross(up)), global_position)


## True while a teleport aims at this spot.
func is_aimed() -> bool:
	return not _aimed_by.is_empty()


func _enter_tree() -> void:
	if not Engine.is_editor_hint() and not _spots.has(self):
		_spots.push_back(self)


func _exit_tree() -> void:
	_spots.erase(self)
	for teleport in _aimed_by.duplicate():
		_set_aimed_by(teleport, false)


func _ready() -> void:
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_marker = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 1.0
	disc.bottom_radius = 1.0
	disc.height = 0.005
	disc.radial_segments = 32
	disc.rings = 1
	disc.material = _material
	_marker.mesh = disc
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_marker, false, Node.INTERNAL_MODE_BACK)
	_arrow = MeshInstance3D.new()
	var arrow := PrismMesh.new()
	arrow.size = Vector3(0.6, 0.6, 0.01)
	arrow.material = _material
	_arrow.mesh = arrow
	# Flat on the floor, its tip towards -Z.
	_arrow.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	_arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marker.add_child(_arrow)
	_update_marker()


# Called by a [GXDKTeleport] when it starts or stops aiming here.
func _set_aimed_by(teleport: GXDKTeleport, aimed: bool) -> void:
	var was := is_aimed()
	if aimed and not _aimed_by.has(teleport):
		_aimed_by.push_back(teleport)
	elif not aimed:
		_aimed_by.erase(teleport)
	if was != is_aimed():
		_update_marker()
		aimed_changed.emit(is_aimed())


func _update_marker() -> void:
	if not _marker:
		return
	_marker.visible = show_marker and enabled
	_marker.scale = Vector3(radius, 1.0, radius)
	_arrow.position = Vector3(0.0, 0.006, 0.0)
	_material.albedo_color = aimed_color if is_aimed() else color
