#-------------------------------------------------------------------------------
# gxdk_room_plane.gd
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

class_name GXDKRoomPlane
extends RefCounted


## A flat surface of the real room
##
## A floor, wall, ceiling, table or any other flat surface the XR runtime found
## in the player's room, as [GXDKRoom] reports it. The plane lies in the X-Y
## plane of [member transform] and its normal is the +Z axis, as OpenXR's
## planes. [member transform] is in the [GXDKRoom]'s space (the tracking space
## when the room sits at the origin of its [XROrigin3D]); use
## [method GXDKRoom.get_plane_global_transform] for the global one.


## Orientation of the plane, as the runtime reports it.
enum Alignment {
	HORIZONTAL_UP,		## Horizontal, facing up (floor, table).
	HORIZONTAL_DOWN,	## Horizontal, facing down (ceiling).
	VERTICAL,			## Vertical (wall, door).
	ARBITRARY,			## Any other orientation.
}


## Label of the floor.
const LABEL_FLOOR := "floor"

## Label of a wall.
const LABEL_WALL := "wall"

## Label of the ceiling.
const LABEL_CEILING := "ceiling"

## Label of a table.
const LABEL_TABLE := "table"

## Label of a plane the runtime did not classify.
const LABEL_OTHER := "other"


#region Public variables
## Unique name of the plane (the [XRServer] tracker's name, or the id given to
## [method GXDKRoom.add_plane]).
var id : StringName

## What the plane is, in lower case: [constant LABEL_FLOOR],
## [constant LABEL_WALL], [constant LABEL_CEILING], [constant LABEL_TABLE],
## [constant LABEL_OTHER] or another label the runtime reports.
var label : String = LABEL_OTHER

## Orientation of the plane.
var alignment : Alignment = Alignment.ARBITRARY

## Centre and orientation of the plane in the [GXDKRoom]'s space. The plane is
## its X-Y plane and the normal its +Z axis.
var transform : Transform3D = Transform3D()

## Size of the plane's rectangle along its X and Y axes, in metres.
var size : Vector2 = Vector2.ZERO

## Mesh of the plane's exact outline when the runtime gives one (null
## otherwise), placed with [member mesh_offset] relative to [member transform].
var mesh : Mesh

## Offset of [member mesh] relative to [member transform].
var mesh_offset : Transform3D = Transform3D()

## The [XRServer] tracker the plane comes from, or null if it was added with
## [method GXDKRoom.add_plane].
var tracker : XRPositionalTracker
#endregion


#region Public functions
## Returns [param raw_label] as a plane label: lower case, with
## [code]"uncategorized"[/code], [code]"unknown"[/code] and an empty label
## turned into [constant LABEL_OTHER].
static func normalize_label(raw_label : String) -> String:
	var result := raw_label.strip_edges().to_lower().replace(" ", "_")
	if result.is_empty() or result == "uncategorized" or result == "unknown":
		return LABEL_OTHER
	return result


## Returns the plane's normal (its +Z axis) in the [GXDKRoom]'s space.
func get_normal() -> Vector3:
	return transform.basis.z.normalized()


## Returns the signed distance from [param point] (in the [GXDKRoom]'s space) to
## the plane: positive on the side the normal points to.
func distance_to(point : Vector3) -> float:
	return get_normal().dot(point - transform.origin)


## Returns the point of the plane's rectangle closest to [param point] (both in
## the [GXDKRoom]'s space).
func get_closest_point(point : Vector3) -> Vector3:
	var local := transform.affine_inverse() * point
	local.x = clampf(local.x, -size.x * 0.5, size.x * 0.5)
	local.y = clampf(local.y, -size.y * 0.5, size.y * 0.5)
	local.z = 0.0
	return transform * local


## Returns true if [param point] (in the [GXDKRoom]'s space), projected on the
## plane, falls inside its rectangle grown by [param margin] metres.
func contains_point(point : Vector3, margin : float = 0.0) -> bool:
	var local := transform.affine_inverse() * point
	return absf(local.x) <= size.x * 0.5 + margin and absf(local.y) <= size.y * 0.5 + margin


## Returns a box shape that covers the plane's rectangle with
## [param thickness] metres along its normal. Place it at [member transform]
## moved back by half the thickness, so the plane is its front face (see
## [method get_shape_transform]).
func get_shape(thickness : float = 0.05) -> BoxShape3D:
	var shape := BoxShape3D.new()
	shape.size = Vector3(maxf(size.x, 0.001), maxf(size.y, 0.001), maxf(thickness, 0.001))
	return shape


## Returns where to place the shape of [method get_shape] so the plane is its
## front face, in the [GXDKRoom]'s space.
func get_shape_transform(thickness : float = 0.05) -> Transform3D:
	return transform.translated_local(Vector3(0.0, 0.0, -maxf(thickness, 0.001) * 0.5))
#endregion
