#-------------------------------------------------------------------------------
# gxdk_grab_surface.gd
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
class_name GXDKGrabSurface
extends RefCounted

## GXDK Grab Surface
##
## Surface of a grabbable object for [GXDKFingerPoseSolver]: the collision shapes
## ([CollisionShape3D]) of a [CollisionObject3D], with their global transform at the moment it is
## created. If the body moves, create another one with [method from_body].[br]
## Box, sphere, cylinder and capsule are measured with their signed distance (exact and without
## physics, it works in the editor and headless). The other shapes (convex, triangles, height
## maps…) are queried from the physics engine with
## [method PhysicsDirectSpaceState3D.intersect_shape] and
## [method PhysicsDirectSpaceState3D.intersect_ray], filtering by this body: they only say whether
## a point touches or not, and need the body to be in a world.


#region Enums
## Shape kind.
enum ShapeKind { BOX, SPHERE, CYLINDER, CAPSULE, OTHER }
#endregion


#region Constants
## Distance [method get_distance] returns for a point far from the shapes that can only be
## queried through physics.
const FAR := 1.0
## Radius of the sphere a point is queried with through physics.
const PROBE_RADIUS := 0.001
#endregion


#region Public variables
## Body the shapes come from.
var body: CollisionObject3D
#endregion


#region Private variables
# Each shape: [ShapeKind, global transform, inverse, sizes, scale, Shape3D].
var _shapes: Array = []
var _probe: PhysicsShapeQueryParameters3D
#endregion


#region Public functions
## Creates the surface with the active [CollisionShape3D]s of [param p_body] (also those inside
## child nodes, except those of other [CollisionObject3D]s).
static func from_body(p_body: CollisionObject3D) -> GXDKGrabSurface:
	var s := GXDKGrabSurface.new()
	s.body = p_body
	if p_body:
		s._collect(p_body)
	return s


## Returns [code]true[/code] if there is no shape.
func is_empty() -> bool:
	return _shapes.is_empty()


## Returns [code]true[/code] if a shape can only be queried through physics.
func needs_physics() -> bool:
	for s: Array in _shapes:
		if s[0] == ShapeKind.OTHER:
			return true
	return false


## Signed distance (m) from [param point] (global) to the surface: negative inside. With shapes
## only queried through physics, it gives [code]-PROBE_RADIUS[/code] if it touches and
## [constant FAR] if not.
func get_distance(point: Vector3) -> float:
	var d := INF
	for s: Array in _shapes:
		var kind: int = s[0]
		if kind == ShapeKind.OTHER:
			if _probe_touches(point, PROBE_RADIUS):
				d = minf(d, -PROBE_RADIUS)
			else:
				d = minf(d, FAR)
			continue
		var p: Vector3 = (s[2] as Transform3D) * point
		d = minf(d, _sdf(kind, p, s[3]) * float(s[4]))
	return d


## Returns [code]true[/code] if a point of [param points] (global) is closer than [param margin]
## to the surface (or inside).
func touches(points: PackedVector3Array, margin: float) -> bool:
	for s: Array in _shapes:
		var kind: int = s[0]
		if kind == ShapeKind.OTHER:
			for point in points:
				if _probe_touches(point, maxf(margin, PROBE_RADIUS)):
					return true
			continue
		var inv: Transform3D = s[2]
		var dims: Vector3 = s[3]
		var limit: float = margin / float(s[4])
		for point in points:
			if _sdf(kind, inv * point, dims) < limit:
				return true
	return false


## Minimum signed distance from [param points] (global) to the surface.
func get_min_distance(points: PackedVector3Array) -> float:
	var d := INF
	for point in points:
		d = minf(d, get_distance(point))
	return d


## Outward normal at [param point] (global), near the surface. With shapes only queried through
## physics, it gives [constant Vector3.ZERO]: use [method intersect_ray]'s.
func get_normal(point: Vector3) -> Vector3:
	var h := 0.0001
	var g := Vector3(
		get_distance(point + Vector3(h, 0, 0)) - get_distance(point - Vector3(h, 0, 0)),
		get_distance(point + Vector3(0, h, 0)) - get_distance(point - Vector3(0, h, 0)),
		get_distance(point + Vector3(0, 0, h)) - get_distance(point - Vector3(0, 0, h)))
	if g.length_squared() < 1e-12 or absf(get_distance(point)) >= FAR:
		return Vector3.ZERO
	return g.normalized()


## First point of the surface on the segment from [param from] to [param to] (global):
## [code]{ "position": Vector3, "normal": Vector3 }[/code], or empty if it does not cross it.
func intersect_ray(from: Vector3, to: Vector3) -> Dictionary:
	var best := {}
	var best_t := INF
	var length := from.distance_to(to)
	if length < 1e-6:
		return best
	var dir := (to - from) / length
	for s: Array in _shapes:
		var kind: int = s[0]
		if kind == ShapeKind.OTHER:
			continue
		var t := _trace(kind, s[2], s[3], float(s[4]), from, dir, length)
		if t < best_t:
			best_t = t
	if best_t < INF:
		var p := from + dir * best_t
		best = { "position": p, "normal": get_normal(p) }
	if needs_physics():
		var hit := _physics_ray(from, to)
		if not hit.is_empty() and from.distance_to(hit["position"]) < best_t:
			best = hit
	return best


## Box that wraps the shapes, in [member body]'s space.
func get_local_aabb() -> AABB:
	var aabb := AABB()
	var first := true
	if not body:
		return aabb
	var to_body := (body as Node3D).global_transform.affine_inverse()
	for s: Array in _shapes:
		var shape_aabb := _shape_aabb(s)
		for i in 8:
			var corner := to_body * ((s[1] as Transform3D) * shape_aabb.get_endpoint(i))
			if first:
				aabb = AABB(corner, Vector3.ZERO)
				first = false
			else:
				aabb = aabb.expand(corner)
	return aabb
#endregion


#region Private functions
func _collect(node: Node) -> void:
	for child in node.get_children():
		if child is CollisionObject3D:
			continue
		if child is CollisionShape3D:
			var cs: CollisionShape3D = child
			if not cs.disabled and cs.shape and cs.is_inside_tree():
				_add_shape(cs.shape, cs.global_transform)
		_collect(child)


func _add_shape(shape: Shape3D, xform: Transform3D) -> void:
	var kind := ShapeKind.OTHER
	var dims := Vector3.ZERO
	if shape is BoxShape3D:
		kind = ShapeKind.BOX
		dims = (shape as BoxShape3D).size * 0.5
	elif shape is SphereShape3D:
		kind = ShapeKind.SPHERE
		dims.x = (shape as SphereShape3D).radius
	elif shape is CylinderShape3D:
		kind = ShapeKind.CYLINDER
		dims = Vector3((shape as CylinderShape3D).radius, (shape as CylinderShape3D).height * 0.5, 0)
	elif shape is CapsuleShape3D:
		kind = ShapeKind.CAPSULE
		var r := (shape as CapsuleShape3D).radius
		dims = Vector3(r, maxf((shape as CapsuleShape3D).height * 0.5 - r, 0.0), 0)
	var scale := xform.basis.get_scale()
	_shapes.append([kind, xform, xform.affine_inverse(), dims, (scale.x + scale.y + scale.z) / 3.0,
		shape])


static func _sdf(kind: int, p: Vector3, dims: Vector3) -> float:
	match kind:
		ShapeKind.BOX:
			var q := p.abs() - dims
			return q.max(Vector3.ZERO).length() + minf(maxf(q.x, maxf(q.y, q.z)), 0.0)
		ShapeKind.SPHERE:
			return p.length() - dims.x
		ShapeKind.CYLINDER:
			var d := Vector2(Vector2(p.x, p.z).length() - dims.x, absf(p.y) - dims.y)
			return minf(maxf(d.x, d.y), 0.0) + d.max(Vector2.ZERO).length()
		ShapeKind.CAPSULE:
			return Vector3(p.x, p.y - clampf(p.y, -dims.y, dims.y), p.z).length() - dims.x
	return INF


# March by the signed distance (sphere tracing) in a shape; INF if it does not cross it.
static func _trace(kind: int, inv: Transform3D, dims: Vector3, scale: float, from: Vector3,
		dir: Vector3, length: float) -> float:
	var t := 0.0
	for i in 512:
		var d := _sdf(kind, inv * (from + dir * t), dims) * scale
		if d < 0.00002:
			return t
		t += maxf(d, 0.00002)
		if t > length:
			break
	return INF


func _shape_aabb(s: Array) -> AABB:
	var dims: Vector3 = s[3]
	match int(s[0]):
		ShapeKind.BOX:
			return AABB(-dims, dims * 2.0)
		ShapeKind.SPHERE:
			return AABB(-Vector3.ONE * dims.x, Vector3.ONE * dims.x * 2.0)
		ShapeKind.CYLINDER:
			return AABB(Vector3(-dims.x, -dims.y, -dims.x), Vector3(dims.x, dims.y, dims.x) * 2.0)
		ShapeKind.CAPSULE:
			var e := Vector3(dims.x, dims.y + dims.x, dims.x)
			return AABB(-e, e * 2.0)
	var shape: Shape3D = s[5]
	var mesh := shape.get_debug_mesh()
	return mesh.get_aabb() if mesh else AABB()


func _space() -> PhysicsDirectSpaceState3D:
	if not body or not body.is_inside_tree():
		return null
	var world := (body as Node3D).get_world_3d()
	return world.direct_space_state if world else null


func _probe_touches(point: Vector3, radius: float) -> bool:
	var space := _space()
	if not space:
		return false
	if not _probe:
		_probe = PhysicsShapeQueryParameters3D.new()
		_probe.shape = SphereShape3D.new()
		_probe.collision_mask = body.collision_layer
		_probe.collide_with_areas = body is Area3D
	(_probe.shape as SphereShape3D).radius = radius
	_probe.transform = Transform3D(Basis(), point)
	for r: Dictionary in space.intersect_shape(_probe, 8):
		if r.get("rid") == body.get_rid():
			return true
	return false


func _physics_ray(from: Vector3, to: Vector3) -> Dictionary:
	var space := _space()
	if not space:
		return {}
	var query := PhysicsRayQueryParameters3D.create(from, to, body.collision_layer)
	query.collide_with_areas = body is Area3D
	var exclude: Array[RID] = []
	for i in 8:
		query.exclude = exclude
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return {}
		if hit.get("rid") == body.get_rid():
			return { "position": hit["position"], "normal": hit["normal"] }
		exclude.append(hit.get("rid"))
	return {}
#endregion
